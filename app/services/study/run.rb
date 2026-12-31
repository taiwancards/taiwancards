# frozen_string_literal: true

module Study
  class Run
    RADIX = 36
    RATINGS = Fsrs::Scheduler::RATINGS.keys.map(&:to_s).freeze
    REPEATED = [Fsrs::Scheduler::RATINGS[:again], Fsrs::Scheduler::RATINGS[:hard]].freeze
    PASSED = [Fsrs::Scheduler::RATINGS[:good], Fsrs::Scheduler::RATINGS[:easy]].freeze

    WHOLE_COLLECTION = %w[collection redo].freeze

    class << self
      def start(
        mode:,
        size: nil,
        collection: nil,
        offset: 0,
        now: Time.current,
        random: Random.new,
        beyond_limit: nil
      )
        picker = CardSet.new(now:)
        state = if CardSet::SITTING_MODES.include?(mode)
          sitting_state(picker.sitting(mode:, size:, collection:, random:, beyond_limit:))
        else
          window_state(picker, mode:, size:, collection:, offset: offset.to_i.clamp(0, Collection::MAX_ITEMS))
        end

        deck = picker.deck

        new(
          {
            "sid" => SecureRandom.uuid,
            "mode" => mode,
            "deck" => deck&.id,
            "ex" => deck && !deck.study_settings.examples? ? 0 : nil
          }.merge(state)
        )
          .compacted
      end

      def resume(state) = new(state)

      def pack(lexeme_ids) = lexeme_ids.map { |id| id.to_i.to_s(RADIX) }.join(",")

      def unpack(packed) = packed.to_s.split(",").map { |chunk| chunk.to_i(RADIX) }

      def pack_cards(tokens)
        tokens
          .map do |token|
            lexeme_id, facet = token.split(":")
            "#{lexeme_id.to_i.to_s(RADIX)}#{LexemeMemory.facets.fetch(facet)}"
          end
          .join(",")
      end

      def unpack_cards(packed)
        packed.to_s.split(",").map { |chunk| "#{chunk[0..-2].to_i(RADIX)}:#{LexemeMemory.facets.key(chunk[-1].to_i)}" }
      end

      private

      def sitting_state(tokens) = {"cards" => pack_cards(tokens), "total" => tokens.size}

      def window_state(picker, mode:, size:, collection:, offset:)
        lexeme_ids = picker.select(mode:, size:, collection:, offset:).first(CardSet::SITTING_CAP)
        whole = WHOLE_COLLECTION.include?(mode) && collection.present?

        {
          "col" => whole ? collection.id : nil,
          "off" => whole && offset.positive? ? offset : nil,
          "ids" => whole ? nil : pack(lexeme_ids),
          "facets" => picker.facets.join(","),
          "total" => picker.tokens(lexeme_ids).size
        }
      end
    end

    def initialize(state)
      @state = state.to_h.stringify_keys
    end

    attr_reader :state

    def compacted
      @state = @state.compact
      self
    end

    def mode = @state["mode"].presence || "daily"

    def session_id = @state["sid"].presence

    def collection_id = @state["col"]

    def offset = @state["off"].to_i

    def total = @state.key?("cards") ? all_tokens.size : @state["total"].to_i

    def deck? = @state["deck"].present?

    def deck_id = @state["deck"]

    def next_sitting? = @state.key?("cards") && total.positive?

    def examples? = @state["ex"].nil?

    def head = queue.first

    def remaining = queue.size

    def done = latest_ratings.count { |_token, rating| PASSED.include?(rating) }

    def shaky = repeated.size

    def again = ratings.count { |rating| REPEATED.include?(rating) }

    def queue
      @queue ||= pending + repeated
    end

    def next_offset = offset + CardSet::SITTING_CAP

    def more?
      return false if collection_id.blank?

      units&.count.to_i > next_offset
    end

    def collection
      return if collection_id.blank?

      return @collection if defined?(@collection)

      @collection = Collection.studyable_by(Current.user).find_by(id: collection_id)
    end

    private

    def lexeme_ids
      @lexeme_ids ||= collection_id.present? ? collection_lexeme_ids : self.class.unpack(@state["ids"])
    end

    def units
      return if collection.nil?

      @units ||= collection.study_units
    end

    def collection_lexeme_ids
      units&.window(offset:, limit: CardSet::SITTING_CAP).to_a
    end

    def facets = @facets ||= @state["facets"].to_s.split(",")

    def pending = all_tokens.reject { |token| latest_ratings.key?(token) }

    def repeated = @repeated ||= latest_ratings.select { |_token, rating| REPEATED.include?(rating) }.keys

    def all_tokens
      @all_tokens ||= if @state.key?("cards")
        existing(self.class.unpack_cards(@state["cards"]))
      elsif lexeme_ids.empty?
        []
      else
        CardSet.new.tokens(lexeme_ids, facets:, derive: !deck?)
      end
    end

    def existing(tokens)
      ids = tokens.map { |token| token.split(":").first.to_i }.uniq
      kept = Lexeme.where(id: ids).pluck(:id).to_set
      tokens.select { |token| kept.include?(token.split(":").first.to_i) }
    end

    def sitting_lexeme_ids
      @sitting_lexeme_ids ||= all_tokens.map { |token| token.split(":").first.to_i }.uniq
    end

    def rows
      @rows ||= if session_id.blank? || sitting_lexeme_ids.empty?
        []
      else
        LexemeReview
          .where(session_id: session_id, lexeme_id: sitting_lexeme_ids)
          .order(:reviewed_at, :id)
          .pluck(:lexeme_id, :facet, :rating)
      end
    end

    def ratings = rows.map(&:last)

    def latest_ratings
      @latest_ratings ||= rows.each_with_object({}) do |(lexeme_id, facet, rating), acc|
        token = "#{lexeme_id}:#{facet}"
        acc.delete(token)
        acc[token] = rating
      end
    end
  end
end

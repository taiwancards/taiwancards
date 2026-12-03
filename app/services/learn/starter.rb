# frozen_string_literal: true

module Learn
  class Starter
    PREFIX = "starter:"
    TRACK_STEPS = %w[zhuyin_theory zhuyin drill].freeze
    READS_ZHUYIN = %w[zhuyin].freeze
    STATES = %i[guest not_offered offered in_progress done skipped].freeze
    UNDERWAY = %i[offered in_progress].freeze

    attr_reader :user

    def self.slug_for(lesson) = "#{PREFIX}#{lesson.slug}"

    def self.completion_slugs = Huayu::StarterTrack.lessons.map { |lesson| slug_for(lesson) }

    def initialize(user)
      @user = user
    end

    def state
      @state ||= if user.nil?
        :guest
      elsif !Huayu::StarterTrack.available?
        :not_offered
      elsif done_count == total
        :done
      elsif reads_zhuyin?
        :not_offered
      elsif user.starter_skipped_at.present?
        :skipped
      elsif done_count.positive?
        :in_progress
      else
        :offered
      end
    end

    STATES.each { |name| define_method(:"#{name}?") { state == name } }

    def underway? = UNDERWAY.include?(state)

    def total = Huayu::StarterTrack.total

    def done_count = completed.size

    def percent = total.zero? ? 0 : ((done_count.to_f / total) * 100).round

    def lesson_done?(lesson) = completed.include?(lesson.slug)

    def next_lesson = Huayu::StarterTrack.lessons.find { |lesson| !lesson_done?(lesson) }

    def first_lesson = Huayu::StarterTrack.lessons.first

    def skip!
      user.starter_skipped_at = Time.current.iso8601
      user.save!
      forget
    end

    def restore!
      user.starter_skipped_at = nil
      user.save!
      forget
    end

    def complete!(lesson, symbols:, words:)
      lexemes = Lexeme.where(id: words.keys).to_a

      ActiveRecord::Base.transaction do
        record_symbols(symbols)
        grade(lexemes, words)
        deck.add_lexemes(lexemes.map(&:id))
        CourseCompletion.record(
          user:,
          slug: self.class.slug_for(lesson),
          score: words.count { |_id, correct| correct },
          total: words.size
        )
        forget
        finish_track if done?
      end

      lexemes
    end

    def deck
      names = I18n.available_locales.map { |locale| I18n.t("starter.deck", locale:) }
      Collection.desks_for(user).find_by(name: names) ||
        Collection.create!(user:, kind: :manual, name: I18n.t("starter.deck", locale: user.locale))
    end

    private

    def reads_zhuyin? = !user.beginner? || READS_ZHUYIN.include?(user.start_level)

    def forget
      @state = nil
      @completed = nil
    end

    def completed
      @completed ||= if user.nil?
        Set.new
      else
        CourseCompletion
          .owned_by(user)
          .where(slug: self.class.completion_slugs)
          .pluck(:slug)
          .to_set { |slug| slug.delete_prefix(PREFIX) }
      end
    end

    def record_symbols(results)
      return if results.empty?

      trainer = Huayu::ZhuyinTrainer.new(user.zhuyin_mastery)
      results.each { |symbol, correct| trainer.record(symbol, correct:) if Huayu::ZhuyinTrainer::ALL.include?(symbol) }
      user.update_zhuyin_mastery!(trainer.mastery)
      user.record_practice_run!(:zhuyin_trainer)
    end

    def grade(lexemes, results)
      activator = Lexemes::Activator.new(user:)
      processor = Lexemes::ReviewProcessor.new

      lexemes.each do |lexeme|
        memory = activator.activate(lexeme, :recognition)
        next unless memory.state_unseen?

        processor.call(memory, rating: results[lexeme.id] ? "good" : "again")
      end
    end

    def finish_track
      user.update!(prefs: user.prefs.merge("path_steps" => user.path_steps_done | TRACK_STEPS))
    end
  end
end

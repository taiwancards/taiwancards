# frozen_string_literal: true

module Research
  class BatchAssigner
    QUOTAS = {
      "tw" => {
        group: {
          "tw_lost" => 6,
          "tw_kept" => 4,
          "tw_k2" => 3,
          "leak_k3" => 6,
          "leak_k2" => 5,
          "origin_tw" => 2,
          "origin_cn" => 2
        }.freeze,
        set: {"origin" => 4, "web" => 24}.freeze
      }.freeze,
      "cn" => {
        group: {
          "tw_lost" => 7,
          "tw_kept" => 4,
          "tw_k2" => 4,
          "leak_k3" => 5,
          "leak_k2" => 4,
          "origin_tw" => 2,
          "origin_cn" => 2
        }.freeze,
        set: {"origin" => 4, "web" => 24}.freeze
      }.freeze
    }.freeze
    CHECKS = %w[tw cn].freeze
    REGULAR = QUOTAS.fetch("tw").fetch(:group).values.sum
    SIZE = REGULAR + CHECKS.length
    PAGE = 5

    Batch = Data.define(:number, :items) do
      def to_client = {batch: number, items: items.map(&:to_client)}
    end

    def initialize(participant, items: Items.current(participant.edition), random: Random.new)
      @participant = participant
      @items = items
      @random = random
    end

    def call
      Batch.new(number: @participant.next_batch, items: with_checks(regular.shuffle(random: @random)))
    end

    private

    def stratum = @items.grouped? ? :group : :set

    def quotas = QUOTAS.fetch(@participant.edition).fetch(stratum)

    def regular
      fresh = @items.regular.reject { |item| seen.include?(item.key) }
      pools = fresh.group_by { |item| item.public_send(stratum) }.transform_values { |members| ordered(members) }
      chosen = []
      shortfalls = quotas.filter_map do |name, quota|
        taken = Array(pools[name]).shift(quota)
        chosen.concat(taken)
        [name, quota - taken.length] if taken.length < quota
      end

      shortfalls.each do |name, missing|
        missing.times do
          donor = donor_for(name, pools)
          break if donor.nil?

          chosen << pools[donor].shift
        end
      end

      chosen
    end

    def donor_for(short, pools)
      wanted = set_of(short)
      pools
        .select { |_, members| members.any? }
        .max_by { |name, members| [set_of(name) == wanted ? 1 : 0, members.length] }
        &.first
    end

    def set_of(name)
      return name if stratum == :set

      @sets ||= @items.regular.to_h { |item| [item.group, item.set] }
      @sets[name]
    end

    def seen = @seen ||= @participant.ratings.pluck(:item_key).to_set

    def ordered(candidates)
      same, total = tallies
      candidates
        .map { |item| [item, @random.rand] }
        .sort_by { |item, shuffle| [same.fetch(item.key, 0), total.fetch(item.key, 0), shuffle] }
        .map(&:first)
    end

    def tallies
      @tallies ||= begin
        ages = ResearchParticipant::AGE_GROUPS.fetch(@participant.age_group, [])
        same_group = ResearchRating.sanitize_sql_array(
          ["COUNT(*) FILTER (WHERE research_participants.background->>'age' IN (?))", ages.presence || [""]]
        )
        rows = ResearchRating
          .joins(:participant)
          .where
          .not(verdict: nil)
          .where
          .not(research_participant_id: @participant.id)
          .where(research_participants: {edition: @participant.edition})
          .group(:item_key)
          .pluck(:item_key, Arel.sql(same_group), Arel.sql("COUNT(*)"))

        [rows.to_h { |key, same, _| [key, same] }, rows.to_h { |key, _, total| [key, total] }]
      end
    end

    def with_checks(regular)
      return regular if regular.length < PAGE

      placed = regular.dup
      CHECKS.each do |expect|
        check = pick_check(expect)
        next if check.nil?

        placed.insert(@random.rand(PAGE..placed.length), check)
      end

      placed
    end

    def pick_check(expect)
      pool = @items.checks(expect)
      fresh = pool.reject { |item| seen.include?(item.key) }
      (fresh.presence || pool).sample(random: @random)
    end
  end
end

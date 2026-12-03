# frozen_string_literal: true

module GoalsHelper
  GOAL_ICONS = {"tocfl" => :stats, "classes" => :decks, "guided" => :study}.freeze

  def goal_icon(goal) = GOAL_ICONS.fetch(goal.to_s, :study)
end

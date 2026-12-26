# frozen_string_literal: true

module Fsrs
  Parameters = Data.define(
    :weights,
    :desired_retention,
    :learning_steps,
    :relearning_steps,
    :maximum_interval,
    :enable_fuzzing
  ) do
    def self.default(**overrides)
      new(
        weights: Model::WEIGHTS,
        desired_retention: 0.9,
        learning_steps: [1, 10],
        relearning_steps: [10],
        maximum_interval: 365,
        enable_fuzzing: true,
        **overrides
      )
    end
  end
end

# frozen_string_literal: true

require "rails_helper"

RSpec.describe Fsrs::Model do
  subject(:model) { described_class.new }

  def walk(history)
    recalls = []
    memory = history.reduce(nil) do |state, (days, grade)|
      recalls << model.retrievability(state, days) if state
      state ? model.next(state, days, grade) : model.first(grade)
    end
    [memory, recalls]
  end

  it "gives the first intervals of the official release" do
    intervals = (1..4).map { |grade| model.interval(model.first(grade), 0.9) }

    expect(intervals[0]).to be_within(1e-9).of(3.8275626e-5)
    expect(intervals[1]).to be_within(1e-5).of(0.5974598)
    expect(intervals[2]).to be_within(1e-5).of(4.7777247)
    expect(intervals[3]).to be_within(1e-3).of(53.869392)
  end

  {
    "a hard word forgotten once" => [
      [[0, 1], [0.0007, 3], [0.0069, 3], [1, 3], [3.5, 2], [8.2, 4], [40, 1], [0.007, 3], [2, 3], [11.3, 3], [120, 3]],
      [32.70067, 302.64019, 8.751129],
      [0.78075, 0.929842, 0.813279, 0.864431, 0.850517, 0.840151, 0.927049, 0.850889, 0.819465, 0.739612]
    ],
    "an easy word with long gaps" => [
      [[0, 4], [54, 3], [200, 2], [365, 3]],
      [277.045224, 1756.264474, 4.592131],
      [0.899887, 0.907647, 0.878881]
    ],
    "a word forgotten twice in a day" => [
      [[0, 3], [0.007, 3], [10, 3], [43, 3], [143, 1], [0.01, 1], [0.02, 3]],
      [2.591491, 6.670205, 9.631427],
      [0.973394, 0.900344, 0.899498, 0.900115, 0.952985, 0.852871]
    ]
  }.each do |name, (history, state, recalls)|
    it "agrees with the reference implementation on #{name}" do
      memory, recalled = walk(history)

      expect(memory.to_h.values).to match(state.map { |value| be_within(value * 1e-5).of(value) })
      expect(recalled).to match(recalls.map { |value| be_within(1e-5).of(value) })
    end
  end

  it "finds the memory that lasts a known number of days" do
    [0.5, 5, 45, 60, 700].each do |days|
      expect(model.days_kept(model.lasting(days, 5.0))).to be_within(days * 1e-6).of(days)
    end
  end
end

# frozen_string_literal: true

class MoveMemoriesToFsrs7 < ActiveRecord::Migration[8.1]
  def up
    change_table("lexeme_memories", bulk: true) do |t|
      t.float("slow_stability")
      t.float("fast_stability")
    end
    LexemeMemory.reset_column_information
    say_with_time("replaying review history") { Fsrs::Replay.new.call.to_a.join(" ") }
  end

  def down
    change_table("lexeme_memories", bulk: true) do |t|
      t.remove("slow_stability", "fast_stability")
    end
  end
end

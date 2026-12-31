# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Indexes behind the choice of new words" do
  def plan(scope)
    connection = Lexeme.connection
    connection.execute("SET LOCAL enable_seqscan = off")
    connection.select_values("EXPLAIN #{scope.select(:id).to_sql}").join("\n")
  end

  it "answers the exclusions from their own small indexes, not from the whole dictionary" do
    expect(plan(Lexeme.unprompted)).to(include("index_lexemes_on_unprompted_pages"))
    expect(plan(Lexeme.taiwan_preferred)).to(include("index_lexemes_on_china_side"))
  end
end

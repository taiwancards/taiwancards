# frozen_string_literal: true

module ResearchItemsHelpers
  def research_check_rows(edition = "tw")
    texts = {
      "tw" => {"tw" => "下課去全聯買便當", "cn" => "這個視頻質量挺好"},
      "cn" => {"tw" => "下课去全联买便当", "cn" => "这个视频质量挺好"}
    }.fetch(edition)

    (1..6).flat_map do |n|
      [
        {"key" => "check-tw-#{n}", "text" => "#{texts["tw"]}#{n}", "expect" => "tw"},
        {"key" => "check-cn-#{n}", "text" => "#{texts["cn"]}#{n}", "expect" => "cn"}
      ]
    end
  end

  def research_rows(origin: 40, web: 40)
    rows = (1..origin).map { |n|
      {"key" => format("o%04d", n), "text" => "第#{n}句很普通的句子", "set" => "origin"}
    }
    rows += (1..web).map { |n| {"key" => format("w%04d", n), "text" => "網路上的第#{n}句話", "set" => "web"} }

    rows + research_check_rows
  end

  def research_group_rows(sizes = {}, edition = "tw")
    sentence = edition == "cn" ? "这是%s的第%d句" : "這是%s的第%d句"
    rows = Research::BatchAssigner::QUOTAS.fetch(edition).fetch(:group).keys.flat_map do |group|
      set = group.start_with?("origin_") ? "origin" : "web"
      (1..sizes.fetch(group, 8)).map do |n|
        {"key" => "#{group}-#{n}", "text" => format(sentence, group, n), "set" => set, "group" => group}
      end
    end

    rows + research_check_rows(edition)
  end

  def research_items(**) = Research::Items.new(research_rows(**))

  def research_group_items(sizes = {}) = Research::Items.new(research_group_rows(sizes))

  def research_cn_items(sizes = {"tw_lost" => 20, "leak_k3" => 20})
    Research::Items.new(
      research_group_rows(sizes, "cn")
    )
  end

  def use_research_items(**)
    allow(Research::Items).to(receive(:current).with("tw").and_return(research_items(**)))
    allow(Research::Items).to(receive(:current).with("cn").and_return(research_cn_items))
  end
end

RSpec.configure { |config| config.include(ResearchItemsHelpers) }

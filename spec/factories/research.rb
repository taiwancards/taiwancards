# frozen_string_literal: true

FactoryBot.define do
  factory(:research_participant) do
    edition { "tw" }
    background { {"age" => "25-29", "grew_up" => "臺北市", "china_stay" => "never"} }
    consented_at { Time.current }

    trait(:mainland) do
      edition { "cn" }
      background { {"age" => "18-24", "grew_up" => "四川省", "outside_stay" => "never"} }
    end
  end

  factory(:research_rating) do
    participant(factory: :research_participant)
    sequence(:item_key) { |n| "o#{n.to_s.rjust(4, "0")}" }
    verdict { 4 }
    batch { 1 }
  end

  factory(:research_contact) do
    edition { "tw" }
    credit { true }
    name { "林小明" }
  end
end

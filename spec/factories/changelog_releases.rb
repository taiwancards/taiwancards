# frozen_string_literal: true

FactoryBot.define do
  factory(:changelog_release) do
    sequence(:version) { |n| "0.#{n}" }
    released_on { Date.new(2026, 11, 1) }
    texts { Locales::STORED.to_h { |key| [key, {"items" => "Release #{version} news in #{key}"}] } }

    trait(:published) do
      status { "published" }
      published_at { Time.current }
    end

    trait(:quiet) do
      announce { false }
    end
  end
end

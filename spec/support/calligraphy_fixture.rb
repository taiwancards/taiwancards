# frozen_string_literal: true

module CalligraphyFixture
  ROOT = Rails.root.join("spec/fixtures/calligraphy")

  def calligraphy_fixture
    Huayu::Calligraphy::FILES.index_with { |name| JSON.parse(ROOT.join("#{name}.json").read) }
  end

  def use_calligraphy(files)
    Huayu::Calligraphy::DATA.each do |name, data|
      empty = Huayu::Calligraphy::LISTS.include?(name) ? [] : {}
      allow(data).to(receive(:value).and_return(files.fetch(name, empty)))
    end
  end
end

RSpec.configure { |config| config.include(CalligraphyFixture) }

# frozen_string_literal: true

module DeferredPartsHelpers
  def opened(path, **)
    get(path, **)
    document = Nokogiri::HTML5(response.body)
    document.css("main turbo-frame[loading=lazy]").each do |frame|
      get(frame["src"], headers: {"Turbo-Frame" => frame["id"]})
      frame.inner_html = Nokogiri::HTML5.fragment(response.body).at_css("turbo-frame[id='#{frame["id"]}']").inner_html
    end

    document
  end
end

RSpec.configure { |config| config.include(DeferredPartsHelpers, type: :request) }

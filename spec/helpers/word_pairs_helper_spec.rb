# frozen_string_literal: true

require "rails_helper"

RSpec.describe WordPairsHelper do
  it "finds a page with a name for every link of a set" do
    helper.extend(CourseHelper, EverydayHelper)

    Huayu::WordPairs.lessons.each do |pair|
      pair.links.each do |link|
        section, _label, path = helper.course_link(link)
        expect([section, path]).to(all(be_present), "#{pair.slug} #{link.type} #{link.ref}")
      end
    end
  end
end

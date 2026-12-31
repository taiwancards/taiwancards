# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Old Chinese lessons", :no_auth do
  let(:lessons) { Huayu::OldChineseLessons.lessons }

  def page(path)
    get(path)
    response.parsed_body
  end

  it "lists every lesson" do
    links = page("/ru/old-chinese").css("main a[href^='/ru/old-chinese/']").pluck("href")

    expect(links).to(eq(lessons.map { |lesson| "/ru/old-chinese/#{lesson.slug}" }))
  end

  it "belongs to the Russian edition alone" do
    (Locales::ALL - %w[ru]).each do |locale|
      get("/#{locale}/old-chinese")

      expect(response).to(redirect_to("/#{locale}/chengyu"), locale)
    end
  end

  it "opens every lesson with a card for each sign and a picture for each ancient form" do
    lessons.each do |lesson|
      html = page("/ru/old-chinese/#{lesson.slug}")
      cards = html.css("template[data-wenyan-text-target='card']").pluck("data-word")

      expect(response).to(have_http_status(:ok), lesson.slug)
      expect(html.text).not_to(include("ranslation missing"), lesson.slug)
      expect(html.css(".oc-sign").pluck("data-word")).to(eq(cards), lesson.slug)
      expect(html.css(".oc-signs img").size).to(eq(lesson.signs.count(&:glyph)), lesson.slug)
      expect(html.css("[data-controller='course-task']").size).to(eq(lesson.tasks.size), lesson.slug)
    end
  end

  it "marks a disputed sign and names every reconstruction as a guess" do
    lessons.each do |lesson|
      expect(lesson.signs.map(&:sure) - Huayu::OldChineseLessons::CERTAINTY).to(be_empty, lesson.slug)
      expect(lesson.rhymes.flat_map { |rhyme| rhyme.old.values }).to(all(start_with("*")), lesson.slug)
      expect(page("/ru/old-chinese/#{lesson.slug}").css(".oc-sign.is-disputed").size).to(
        eq(lesson.signs.count(&:disputed?)),
        lesson.slug
      )
    end
  end

  it "stays apart from the dictionary, the frequencies and the study decks" do
    readers = Rails.root.glob("{app,lib,config,db}/**/*.{rb,rake,slim,js}").select { |file|
      file.read.match?(/OldChineseLessons|old_chinese_lessons/)
    }

    expect(readers.map { |file| file.relative_path_from(Rails.root).to_s }).to(
      match_array(
        %w[
          app/controllers/old_chinese_controller.rb
          app/helpers/nav_helper.rb
          app/services/admin/page_labels.rb
          app/services/huayu/old_chinese_lessons.rb
          app/services/huayu/source_audit.rb
          app/services/site/sitemap.rb
        ]
      )
    )
  end

  it "answers 404 to an unknown lesson" do
    get("/ru/old-chinese/nothing-here")

    expect(response).to(have_http_status(:not_found))
  end
end

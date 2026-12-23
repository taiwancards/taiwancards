# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The names of the pronunciation drills" do
  it "exist for every drill in every edition, and only the English edition reads English" do
    english = I18n.t("pronunciation.sections.names", locale: :en)

    (I18n.available_locales - [:en]).each do |locale|
      names = I18n.t("pronunciation.sections.names", locale:)
      expect(names.keys.map(&:to_s)).to(match_array(Pronunciation::Drills::SHORT.keys))
      expect(names[:initials_nasal_lateral]).not_to(eq(english[:initials_nasal_lateral]))
    end
  end
end

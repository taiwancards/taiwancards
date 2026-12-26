# frozen_string_literal: true

module FeaturesHelper
  NUMERALS = %w[一 二 三 四 五 六 七].freeze

  MOTTO = %w[學臺灣的華語 過臺灣的生活].freeze

  AUTHOR_URL = "https://dpat.in"

  TRUST = %w[sources real measured written open].freeze

  SECTIONS = {
    learn: %w[session sides deck],
    course: %w[course grammar graded],
    dictionary: %w[words particles links],
    sound: %w[pronunciation tones dictation],
    writing: %w[strokes cangjie],
    exam: %w[papers plan],
    life: %w[everyday notices city]
  }.freeze

  COUNTED = {
    "course" => :course,
    "grammar" => :grammar,
    "graded" => :graded,
    "particles" => :particles,
    "strokes" => :characters,
    "cangjie" => :cangjie,
    "papers" => :exams
  }.freeze

  OPEN = {"course" => :course_path, "grammar" => :grammar_path, "graded" => :graded_path,
          "papers" => :exams_path}.freeze

  def feature_counts(starts) = COUNTED.transform_values { |section| starts.count(section) }

  def feature_text(key, count = nil)
    text = count ? t(key, count:, number: number_with_delimiter(count).tr(" ", "\u00A0")) : t(key)
    mark_script(text)
  end
end

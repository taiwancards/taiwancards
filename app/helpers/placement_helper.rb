# frozen_string_literal: true

module PlacementHelper
  TOCFL_BANDS = {1 => "Novice 1", 2 => "Novice 2", 3 => "A1", 4 => "A2", 5 => "B1", 6 => "B2", 7 => "C"}.freeze
  FRACTIONS = [nil, "⅓", "½", "⅔"].freeze
  NEXT_STEPS_SHOWN = 3
  WEAK_SHARE = 0.5
  GAP = -> (facts, higher, lower) {
    skills = facts[:skills]
    skills.key?(higher) && skills.key?(lower) ? skills[higher] - skills[lower] : 0
  }

  NEXT_STEPS = [
    ["starter", -> (facts) { facts[:grade].zero? }, -> (view, _facts) { view.course_path(anchor: "stage-starter") }],
    [
      "ear",
      -> (facts) { GAP.call(facts, "reading", "listening") >= 2 },
      -> (view, _facts) { view.practice_dictation_path }
    ],
    [
      "characters",
      -> (facts) { GAP.call(facts, "listening", "characters") >= 2 },
      -> (view, _facts) { view.characters_path }
    ],
    [
      "zhuyin",
      -> (facts) { facts[:zhuyin_shown] && facts[:diagnostics].fetch("script", 1.0) < WEAK_SHARE },
      -> (view, _facts) { view.zhuyin_training_path }
    ],
    [
      "grammar",
      -> (facts) { GAP.call(facts, "reading", "grammar") >= 1 },
      -> (view, facts) { view.grammar_path(level: facts[:grammar_level]) }
    ],
    [
      "traditional",
      -> (facts) { facts[:china] && facts[:simplified] && facts[:diagnostics].fetch("traditional", 1.0) < WEAK_SHARE },
      -> (view, _facts) { view.variants_path(section: "glyph") }
    ]
  ].freeze

  def placement_band(grade)
    TOCFL_BANDS[grade.to_i] || "—"
  end

  def placement_band_label(grade) = grade.to_i.zero? ? t("placement.band_zero") : placement_band(grade)

  def placement_level_text(grade)
    return t("placement.result_zero") if grade.to_i.zero?

    t("placement.result_level", grade:, band: placement_band(grade))
  end

  def placement_result_label(test)
    base = t("placement.result_level", grade: test.result_grade, band: placement_band(test.result_grade))
    fraction = FRACTIONS[(test.position * FRACTIONS.length).floor.clamp(0, FRACTIONS.length - 1)]
    fraction ? "#{base} + #{fraction}" : base
  end

  def placement_grade_options
    (0..Placement::Ability::MAX_GRADE).map do |grade|
      label = grade.zero? ? t("placement.result_zero") : t(
        "placement.result_level",
        grade:,
        band: placement_band(grade)
      )
      [label, grade]
    end
  end

  def placement_choice_label(axis, choice)
    return t("tones.names.#{choice}", default: choice) if axis == "tones"

    choice
  end

  def placement_prompt_class(item)
    case item["axis"]
    when "sentences", "grammar"
      "text-2xl leading-relaxed"
    when "taiwan"
      "text-xl"
    else
      "text-4xl"
    end
  end

  def placement_next_steps(test)
    facts = {
      grade: test.result_grade.to_i,
      skills: test.skills.transform_values { |row| row["grade"].to_i },
      diagnostics: test.diagnostics,
      simplified: test.intake_result.simplified?,
      china: Locales.compares_china?,
      zhuyin_shown: show_zhuyin?,
      grammar_level: grammar_level_for(test.result_grade.to_i)
    }

    NEXT_STEPS
      .select { |_key, applies, _path| applies.call(facts) }
      .first(NEXT_STEPS_SHOWN)
      .map { |key, _applies, path| [key, path.call(self, facts)] }
  end

  def level_label(value)
    case value
    when "zero"
      t("auth.levels.zero")
    when "phonetics"
      t("auth.levels.phonetics")
    else
      t("placement.result_level", grade: value, band: placement_band(value))
    end
  end

  private

  def grammar_level_for(grade)
    levels = Huayu::GrammarLessons.levels.keys
    levels.select { |level| level <= [grade, 1].max }.max || levels.min
  end
end

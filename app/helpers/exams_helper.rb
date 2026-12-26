# frozen_string_literal: true

module ExamsHelper
  def exam_level_name(name)
    case name.to_s
    when /\ALevel (\d)\z/
      t("exams.player.level_n", n: Regexp.last_match(1))
    when /\ANovice (\d)\z/
      t("exams.player.novice_n", n: Regexp.last_match(1))
    else
      name
    end
  end

  def exam_band_name(band) = band == "Novice" ? band : t("exams.band", band:)

  def exam_sets_by_type(papers)
    papers
      .group_by { |paper| [paper.skill, paper.type] }
      .sort_by { |(skill, type), _| [Huayu::TocflPapers::SKILLS.index(skill), Huayu::TocflPapers::TYPES.index(type)] }
      .group_by { |(skill, _), _| skill }
      .transform_values { |rows| rows.map { |(_, _), sets| sets.sort_by(&:set) } }
  end

  def exam_best_label(best, bundle)
    label = t("exams.best", score: best.score, total: best.total)
    scaled = bundle&.scaled(best.score)
    scaled ? "#{label} · #{scaled}/#{bundle.scale_max}" : label
  end

  def exam_plays(plays)
    case plays
    when 1
      t("exams.plays_once")
    when 2
      t("exams.plays_twice")
    else
      t("exams.plays_many", count: plays)
    end
  end

  def exam_speaking_type(type)
    part = type[/\Apart(\d)\z/, 1]
    part ? t("exams.player.part", n: part) : t("exams.speaking.types.#{type}")
  end

  def exam_speaking_strings
    t("exams.speaking.room").merge(t("pronunciation").slice(:mic_denied, :mic_missing, :mic_insecure))
  end

  BARE_PART_TITLE = /\A第[一二三四五六七八九十]+部分(?:\s*Part\s+\w+)?\z/i

  def exam_part_title(title) = title.to_s.strip.match?(BARE_PART_TITLE) ? nil : title

  def exam_part_line(part, listening:)
    line = [t("exams.player.part", n: part.id), exam_part_title(part.title),
            t("exams.questions", count: part.count)].compact.join(
              " · "
            )
    listening ? "#{line} · #{exam_plays(part.plays)}" : line
  end
end

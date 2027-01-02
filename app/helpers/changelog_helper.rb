# frozen_string_literal: true

module ChangelogHelper
  QUIET_AREAS = %w[
    study_sessions
    exams
    tocfl#exam
    course#exam
    scans
    pronunciation
    pronunciation_judgments
    warmups
    reader
    stories#show
    onboarding
    placement_tests
    triage
    doors
    starter_lessons
    practice#drill
    practice#typing
    tones#drill
    dictations
    numbers
    zhuyin_trainings
    writing
    liangci#game
    admin/changelog_releases
  ]
    .to_set
    .freeze

  SETTLING_IN = 1.day
  SHORT_TAIL = /(?<=\p{L})-(?=\p{L}{1,3}(?!\p{L}))/
  ITEM_LINK = "font-medium text-primary underline underline-offset-2 hover:opacity-80"

  def changelog_announcement?
    return false if !authenticated? || changelog_quiet_here? || language_dialog?

    Changelog.current.announce_to?(current_user) && !changelog_waits_for_first_steps?
  end

  def changelog_waits_for_first_steps?
    current_user.created_at > SETTLING_IN.ago && Learn::FirstSteps.new(current_user).show?
  end

  def changelog_quiet_here?
    QUIET_AREAS.include?(controller_path) || QUIET_AREAS.include?("#{controller_path}##{action_name}")
  end

  def changelog_dot? = authenticated? && Changelog.current.news_for?(current_user)

  def changelog_line(text)
    parts = ChangelogItem.new(text).parts.map do |part|
      words = changelog_spacing(part.text)
      part.link? ? link_to(words, part.href, class: ITEM_LINK, target: "_blank", rel: "noopener") : words
    end

    safe_join(parts)
  end

  def changelog_plain(text) = changelog_spacing(ChangelogItem.new(text).plain)

  def changelog_spacing(text) = text.gsub(/ (?=[—–] )/, "\u00A0").gsub(SHORT_TAIL, "\u2060-\u2060")

  def changelog_dateline(release)
    safe_join(
      [
        tag.span(t("changelog.version", version: release.version), class: "tabular-nums"),
        tag.span(" · ", class: "font-normal text-muted-foreground", aria: {hidden: true}),
        tag.time(
          l(release.released_on, format: :changelog),
          datetime: release.released_on.iso8601,
          class: "font-normal text-muted-foreground"
        )
      ]
    )
  end
end

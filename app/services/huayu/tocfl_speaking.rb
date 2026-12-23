# frozen_string_literal: true

module Huayu
  class TocflSpeaking
    PATH = "huayu/tocfl_speaking.json"
    DATA = JsonData.new(PATH, default: {}, watch: true)
    SLUG = "speaking"

    Sample = Data.define(:score, :clip, :comment)
    Task = Data.define(:id, :band, :title, :type, :text, :image, :size, :prepare, :answer, :samples) do
      def pictured? = text.blank? || band == "Novice"
    end

    class << self
      def tasks
        Array(DATA.value["tasks"]).map do |row|
          Task.new(
            id: row["id"],
            band: row["band"],
            title: row["title"],
            type: row["type"],
            text: row["text"],
            image: row["image"],
            size: row["size"],
            prepare: row["prepare"].to_i,
            answer: row["answer"].to_i,
            samples: Array(row["samples"]).map { |sample|
              Sample.new(score: sample["score"], clip: clip_path(sample["clip"]), comment: sample["comment"])
            }
          )
        end
      end

      def available? = tasks.any? && TocflBundles.speaking_digest.present?

      def clips = tasks.flat_map { |task| task.samples.map(&:clip) }

      private

      def clip_path(name) = File.join(DATA.value["audio"].to_s, name)
    end
  end
end

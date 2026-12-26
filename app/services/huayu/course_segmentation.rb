# frozen_string_literal: true

module Huayu
  module CourseSegmentation
    DATA = JsonData.new("huayu/course_segmentation.json", default: {}, watch: true)
    BREAK = /[\p{P}\p{So}]/

    module_function

    def cuts = DATA.value

    def cut(clause) = cuts[clause.to_s]

    def parts(text)
      return [text] if cuts.empty?

      text.split(/(#{BREAK}+)/o).each_with_object([]) do |part, out|
        tokens = part.match?(BREAK) ? nil : cut(part)
        if tokens
          out << tokens
        elsif out.last.is_a?(String)
          out[-1] += part
        else
          out << part
        end
      end
    end
  end
end

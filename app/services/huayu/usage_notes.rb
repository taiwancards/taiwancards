# frozen_string_literal: true

module Huayu
  class UsageNotes
    DATA = JsonData.new("huayu/usage_notes.json")

    class << self
      def for(text, locale = I18n.locale) = Locales.pick(data[text.to_s], locale).presence

      def data = DATA.value

      def reset! = DATA.reset!
    end
  end
end

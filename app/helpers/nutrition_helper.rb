# frozen_string_literal: true

module NutritionHelper
  def nutrition_value(row, key)
    value = row.value(key)
    return "—" if value.nil?

    number = number_with_precision(
      value,
      precision: 1,
      strip_insignificant_zeros: true,
      delimiter: t("number.format.delimiter")
    )
    t("nutrition.units.#{key}", number:)
  end

  def nutrition_column(key)
    class_names("font-semibold" => key == "kcal", "hidden sm:table-cell" => %w[protein fat sodium].include?(key))
  end

  def nutrition_words(groups)
    Lexeme
      .where(kind: Lexeme::DICTIONARY_KINDS, text: groups.flat_map { |_group, rows| rows.map(&:word) })
      .visible_to(current_user)
      .in_order_of(:kind, Lexeme::DICTIONARY_KINDS)
      .uniq(&:text)
      .index_by(&:text)
  end
end

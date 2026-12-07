# frozen_string_literal: true

module ContactHelper
  DECOYS = [*"a".."z", *"0".."9", "@", ".", ",", " "].freeze

  def veiled(text)
    random = Random.new(Zlib.crc32(text))
    safe_join(text.each_char.flat_map { |char| [veiled_character(char), veiled_decoy(random)] }.compact)
  end

  def veiled_mail(address, **options)
    tag.a(veiled(address), **options, data: {controller: "veil", veil_code_value: veiled_code(address)})
  end

  private

  def veiled_character(char) = format("&#%d;", char.ord).html_safe

  def veiled_decoy(random)
    return unless random.rand(2).zero?

    tag.span(Array.new(random.rand(1..3)) { DECOYS.sample(random:) }.join, class: "hidden", aria: {hidden: true})
  end

  def veiled_code(text) = Base64.strict_encode64(text.reverse)
end

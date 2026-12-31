# frozen_string_literal: true

module OldChineseHelper
  def old_glyph(file, text, css: "oc-glyph") = image_tag("old_chinese/#{file}", alt: text, class: css, loading: "lazy")

  def old_sign_face(sign)
    return tag.span(sign.text, class: "oc-plain") if sign.glyph.nil?

    safe_join([old_glyph(sign.glyph, sign.text), tag.span(sign.text, class: "oc-modern")])
  end

  def old_form(form, text)
    return old_glyph(form.glyph, "#{text} #{form.era}", css: "oc-form") if form.glyph

    tag.span(text, class: "oc-form")
  end
end

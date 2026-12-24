# frozen_string_literal: true

module HanFontsHelper
  def current_font
    current_user&.font || Fonts::Registry.default
  end

  def html_font
    current_font.id unless current_font.default?
  end

  def font_stylesheet
    return if current_font.default?

    stylesheet_link_tag(current_font.stylesheet, "data-turbo-track": "reload")
  end

  def stored_font_wanted?
    authenticated? && !impersonating? && current_font.default?
  end

  def font_sample_style(font)
    "--font-hanzi:'#{font.sample_family}','#{Fonts::Registry.default.family}'" if font.sliced?
  end

  def font_sample_faces(fonts)
    safe_join(
      fonts.map do |font|
        "@font-face{font-family:'#{font.sample_family}';font-display:swap;" \
          "src:url('#{asset_path(font.sample_asset)}') format('woff2')}"
          .html_safe
      end
    )
  end

  def font_form_data(font)
    return {turbo: false} if font.sliced?

    {
      turbo: false,
      controller: "font-download",
      action: "submit->font-download#apply",
      font_download_url_value: font.url,
      font_download_family_value: font.family,
      font_download_bytes_value: font.bytes,
      font_download_loading_value: t("han_fonts.loading"),
      font_download_failed_value: t("han_fonts.failed")
    }
  end
end

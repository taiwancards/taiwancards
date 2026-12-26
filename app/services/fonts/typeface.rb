# frozen_string_literal: true

module Fonts
  Typeface = Data.define(
    :id,
    :name,
    :latin,
    :family,
    :maker,
    :source_url,
    :license,
    :license_url,
    :category,
    :recommended,
    :delivery,
    :stylesheet,
    :files,
    :download,
    :archive,
    :renamed,
    :hinting,
    :zhuyin,
    :slice_size,
    :page_order,
    :seen,
    :suits,
    :reason,
    :note
  ) do
    def initialize(
      download: nil,
      archive: nil,
      renamed: false,
      hinting: true,
      zhuyin: true,
      slice_size: Slicer::SLICE_SIZE,
      page_order: false,
      reason: {},
      note: {},
      **
    )
      super
    end

    def default? = id == Registry::DEFAULT

    def sliced? = delivery == "sliced"

    def whole? = delivery == "whole"

    def recommended? = recommended

    def prefix = id.dasherize

    def sample_family = "Han Sample #{family}"

    def sample_asset = "#{id}.#{sliced? ? "woff2" : "svg"}"

    def file = whole? ? Registry.builds.fetch(id).fetch("file") : nil

    def bytes = whole? ? Registry.builds.fetch(id).fetch("bytes") : nil

    def megabytes = (bytes / 1.megabyte.to_f).ceil(1)

    def url = whole? ? FontAssets.url_for(file) : nil

    def on_demand
      return unless whole?

      {url:, bytes:, megabytes:, family:, credit: {maker:, license:, license_url:, source_url:}}
    end

    def built_file?(name)
      pattern = sliced? ? /(?:\d{3}-)?(?:core|\d{2,3})-\h{8}\.woff2/ : /\h{8}\.(?:ttf|otf)/
      name.match?(/\A#{Regexp.escape(prefix)}-#{pattern}\z/)
    end

    def text(field) = public_send(field).fetch(I18n.locale.to_s)
  end
end

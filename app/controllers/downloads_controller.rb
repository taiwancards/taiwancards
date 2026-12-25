# frozen_string_literal: true

class DownloadsController < ApplicationController
  allow_unauthenticated_access
  before_action :ask_to_sign_in

  SETTING_LIMIT = 60
  PRINTED = {
    "characters" => %w[level columns paper readings],
    "copybook" => %w[from text part tool script grid cell gray traced empty preset]
  }.freeze

  def characters
    url = Huayu::CharacterSheetPdfs.urls(level).fetch(params[:readings]) { raise ActiveRecord::RecordNotFound }
    @details = {file: "characters", level:, readings: params[:readings]}
    redirect_to(url, allow_other_host: true)
  end

  def tbcl
    raise ActiveRecord::RecordNotFound unless Huayu::TbclReadiness::GRADES.include?(level)

    scope = Huayu::TbclReadiness.new(user: current_user).scope(level).curriculum_order
    send_list(scope, "TBCL #{level}")
  end

  def tocfl
    collection = Collection.tocfl.find(params[:id])
    send_list(collection.lexemes.curriculum_order, collection.name)
  end

  def calligraphy
    file = calligraphy_file
    raise ActiveRecord::RecordNotFound if file.nil?

    @details = {file: "calligraphy", id: file.id, number: file.number}
    redirect_to(file.url, allow_other_host: true)
  end

  def print
    names = PRINTED.fetch(params[:sheet].to_s) { return head(:unprocessable_content) }
    settings = params.fetch(:settings, {}).permit(*names).to_h
    @details = {
      print: params[:sheet],
      **settings.compact_blank.transform_values { |value| value.first(SETTING_LIMIT) }
    }
    head(:no_content)
  end

  private

  def level = params[:level].to_i

  def calligraphy_file
    Huayu::Calligraphy.files.find { |file| file.id == params[:id] && file.number == params[:number].to_i }
  end

  def activity_details = @details

  def counted_format? = true

  def send_list(scope, title)
    export = Lexemes::LevelExport.new(scope.visible_to(current_user), title:, origin: request.base_url)
    @details = {file: "words", list: title}
    send_data(
      export.to_csv,
      type: "text/csv; charset=utf-8",
      disposition: "attachment",
      filename: "#{title.parameterize}.csv"
    )
  end

  def ask_to_sign_in
    return if authenticated?

    redirect_to(login_path(return_to: page_of_file, reason: "download"))
  end

  def page_of_file
    case action_name
    when "characters"
      tbcl_characters_path(id: level)
    when "tbcl"
      tbcl_level_path(level)
    when "tocfl"
      tocfl_level_path(params[:id])
    when "print"
      root_path
    else
      referring_path || calligraphy_path
    end
  end
end

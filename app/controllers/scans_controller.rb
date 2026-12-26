# frozen_string_literal: true

class ScansController < ApplicationController
  include ProgressMarks

  MAX_BODY = (Scans::Upload::MAX_BYTES * Scans::Submission::MAX_PARTS) + 64.kilobytes
  REFUSAL_STATUS = {
    "quota" => :too_many_requests,
    "client" => :too_many_requests,
    "busy" => :service_unavailable,
    "paused" => :service_unavailable,
    "unavailable" => :service_unavailable
  }.freeze

  prepend_before_action :refuse_foreign_request, only: %i[create update words]
  prepend_before_action :refuse_oversized_upload, only: :create

  rate_limit(to: 30, within: 5.minutes, only: :words, name: "scan-words", with: -> { head(:too_many_requests) })
  rate_limit(to: 60, within: 5.minutes, only: :update, name: "scan-edit", with: -> { head(:too_many_requests) })

  def show
    scan = current_user.scans.find_by(id: numeric_id(params[:id]))
    return head(:not_found) if scan.nil?

    scan.fail!("interrupted") if scan.overdue?
    render(json: Scans::Reply.new(scan).as_json)
  end

  def new
    Scan.purge_expired
    @panel = Scans::Panel.new(current_user)
  end

  def create
    upload = Scans::Submission.new(Scans::Submission.files_from(params))
    return refuse(upload.error, :unprocessable_content) unless upload.valid?

    result = Scans::Admission.new(user: current_user, address: request.remote_ip, upload:).call
    return refuse(result.refusal, REFUSAL_STATUS.fetch(result.refusal)) unless result.admitted?

    start_reading(result.scan, upload)
    render(
      json: {poll: scan_path(result.scan, locale: nil), **Scans::Allowance.new(current_user).to_h},
      status: :accepted
    )
  end

  def update
    scan = current_user.scans.find_by(id: numeric_id(params[:id]))
    return head(:not_found) if scan.nil?
    return head(:conflict) unless scan.done?

    text = submitted_text
    return head(:content_too_large) if too_long?(text)
    return head(:unprocessable_content) if text.blank?

    scan.keep_edit!(text)
    head(:no_content)
  end

  def words
    text = submitted_text
    return head(:content_too_large) if too_long?(text)

    body = Huayu::SimpToTrad.convert(text).first
    return head(:unprocessable_content) if body.blank?

    lines = body.lines(chomp: true)
    analyzer = Huayu::TextAnalyzer.new(locale: I18n.locale)
    analyzed = lines.zip(analyzer.analyze_lines(lines, places: true))
    @place_spans = analyzer.place_spans
    render(partial: "scans/words", locals: {lines: analyzed, known_ids: known_lexeme_ids(token_lexeme_ids(analyzed))})
  end

  private

  def too_long?(text) = text.length > Collections::TextPreview::MAX_CHARS

  def submitted_text
    scan = params[:scan]
    text = scan[:text] if scan.is_a?(ActionController::Parameters)
    text.is_a?(String) ? text : ""
  end

  def require_authentication
    return super if action_name == "new"

    head(:unauthorized) unless authenticated?
  end

  def refuse_oversized_upload
    length = request.content_length.to_i
    head(:content_too_large) if length.zero? || length > MAX_BODY
  end

  def refuse_foreign_request
    return head(:forbidden) unless request.origin.present? && request.origin == request.base_url

    head(:forbidden) unless request.headers["Sec-Fetch-Site"].in?([nil, "same-origin"])
  end

  def start_reading(scan, upload)
    ScanJob.perform_later(scan.id, upload.images)
  rescue Concurrent::RejectedExecutionError
    scan.fail!("busy")
  end

  def refuse(reason, status)
    render(json: {error: reason, message: t("scan.refusals.#{reason}")}, status:)
  end
end

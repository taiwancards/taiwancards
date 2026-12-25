# frozen_string_literal: true

class TocflController < ApplicationController
  allow_unauthenticated_access
  publicly_cacheable
  include Paginated
  include ProgressMarks
  include MarkedEntries
  include KanjiBridgeFilter

  PER_PAGE = 600

  def index
    @levels = Huayu::TocflReadiness.new(user: current_user).levels
  end

  def exam
    @levels = Huayu::TocflExam::LEVELS
  end

  def show
    @collection = Collection.tocfl.find(params[:id])
    @stat = Huayu::TocflReadiness.new(user: current_user).stat(@collection)
    ordered = @collection.lexemes.order(Arel.sql("collection_items.position"))
    page, = paginate(bridge_filtered(ordered), per_page: PER_PAGE, total: (@stat.total unless bridge_kind))
    @marked = marked_entries(ordered)
    @lexemes = page.to_a
    load_progress(@lexemes + @marked)
  end
end

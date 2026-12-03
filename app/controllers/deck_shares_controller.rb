# frozen_string_literal: true

class DeckSharesController < ApplicationController
  LISTED = 100

  allow_unauthenticated_access only: :show

  rate_limit to: 20, within: 1.hour, only: :create, with: -> { turn_away(t("shares.too_many"), :too_many_requests) }
  rate_limit to: 30, within: 1.hour, only: :accept, with: -> { redirect_to(desks_path, alert: t("shares.too_many")) }

  before_action :keep_private, only: :show
  before_action :set_share, only: %i[show accept]
  before_action :set_own_share, only: :destroy
  before_action :send_author_home, only: %i[show accept]
  before_action :mourn_dead_link, only: %i[show accept]

  helper_method :share_link

  def index
    @shares = DeckShare
      .where(user: current_user)
      .listed
      .includes(:collection, :collection_group)
      .recent
      .limit(LISTED)
  end

  def create
    share = build_share
    return turn_away(t("shares.missing"), :not_found) if share.nil?

    respond_to do |format|
      format.json {
        render(json: {url: share_link(share), page: deck_shares_path, toast: toast(t("shares.link_copied"))})
      }
      format.html { redirect_to(deck_shares_path, notice: t("shares.created")) }
    end
  end

  def show
    @preview = Decks::Preview.new(current_user).call(@share.content)
    @acceptance = @share.acceptance_for(current_user)
    @copy = @acceptance&.copy
  end

  def accept
    result = Decks::Restore.new(current_user, only_new: params[:only_new].present?).call(@share.content)
    return redirect_to(desks_path, alert: t("shares.nothing_copied")) if result.decks.empty?

    @share.taken_by!(current_user, result.group || result.decks.first) unless @share.owned_by?(current_user)
    redirect_to(destination_for(result), notice: t("shares.copied", count: result.cards))
  end

  def destroy
    @share.revoke!
    redirect_to(deck_shares_path, notice: t("shares.revoked"))
  end

  private

  def share_link(share) = deck_share_url(token: share.token, locale: nil)

  def toast(message, alert: false)
    render_to_string(partial: "shared/toast", formats: [:html], locals: {message:, alert:})
  end

  def keep_private
    no_store
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
  end

  def set_share
    @share = DeckShare.find_by(token: params[:token].to_s)
    raise ActiveRecord::RecordNotFound if @share.nil?
  end

  def set_own_share
    @share = DeckShare.where(user: current_user).find_by(token: params[:token].to_s)
    raise ActiveRecord::RecordNotFound if @share.nil?
  end

  def send_author_home
    return unless @share.owned_by?(current_user) && @share.status == :live

    redirect_to(@share.kind_group? ? group_path(@share.collection_group) : my_desk_path(@share.collection))
  end

  def mourn_dead_link
    render(:dead, status: :gone) unless @share.readable?
  end

  def turn_away(message, status)
    respond_to do |format|
      format.json { render(json: {toast: toast(message, alert: true)}, status:) }
      format.any { redirect_to(desks_path, alert: message) }
    end
  end

  def build_share
    if params[:group_id].present?
      group = CollectionGroup.owned_by(current_user).find_by(id: numeric_id(params[:group_id]))
      group && Decks::Sharing.publish_group(group, user: current_user)
    else
      deck = Collection.desks_for(current_user).find_by(id: numeric_id(params[:deck_id]))
      deck && Decks::Sharing.publish_deck(deck, user: current_user)
    end
  end

  def destination_for(result)
    result.group ? group_path(result.group) : my_desk_path(result.decks.first)
  end
end

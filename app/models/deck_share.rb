# frozen_string_literal: true

class DeckShare < ApplicationRecord
  TOKEN_BYTES = 12
  READABLE = %i[live snapshot].freeze

  belongs_to :user
  belongs_to :collection, optional: true
  belongs_to :collection_group, optional: true
  has_many :acceptances, class_name: "DeckShareAcceptance", inverse_of: :deck_share

  enum :kind, {deck: 0, group: 1}, prefix: true

  validates :name, presence: true, length: {maximum: 200}
  validates :token, presence: true, uniqueness: true

  before_validation :assign_token, on: :create

  scope :unrevoked, -> { where(revoked_at: nil) }
  scope :recent, -> { order(created_at: :desc) }
  scope(
    :listed,
    -> {
      unrevoked.where(
        "collection_id IS NOT NULL OR collection_group_id IS NOT NULL OR (payload <> '{}'::jsonb AND expires_at > ?)",
        Time.current
      )
    }
  )

  def self.source_column(source) = source.is_a?(CollectionGroup) ? :collection_group_id : :collection_id

  def self.current_for(source) = unrevoked.find_by(source_column(source) => source.id)

  def to_param = token

  def status
    return :revoked if revoked?
    return :live if source
    return :removed if payload.blank?

    expired? ? :expired : :snapshot
  end

  def readable? = READABLE.include?(status)

  def revoked? = revoked_at.present?

  def expired? = expires_at.present? && expires_at.past?

  def source = collection || collection_group

  def title = source&.name || name

  def owned_by?(someone) = someone.present? && user_id == someone.id

  def content
    @content ||= case status
    when :live
      sync_name!
      kind_group? ? Decks::Snapshot.of_group(collection_group) : Decks::Snapshot.of_deck(collection)
    when :snapshot
      payload
    else
      {}
    end
  end

  def sync_name!
    update_column(:name, source.name) if source && name != source.name
  end

  def revoke!
    update_column(:revoked_at, Time.current)
  end

  def acceptance_for(someone)
    return if someone.nil?

    acceptances.find_by(user: someone)
  end

  def taken_by!(someone, copy)
    target = {:collection_id => nil, :collection_group_id => nil, self.class.source_column(copy) => copy.id}
    now = Time.current
    transaction do
      added = DeckShareAcceptance.insert_all(
        [{deck_share_id: id, user_id: someone.id, **target, created_at: now, updated_at: now}],
        unique_by: %i[deck_share_id user_id],
        returning: %i[id]
      )
      if added.rows.any?
        self.class.where(id:).update_all("accepted_count = accepted_count + 1")
      else
        acceptances.where(user: someone).update_all(**target, updated_at: now)
      end
    end
  end

  private

  def assign_token
    self.token ||= SecureRandom.urlsafe_base64(TOKEN_BYTES)
  end
end

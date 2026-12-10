# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Deck sharing" do
  let(:owner) { create(:user, name: "Mei Lin Chen") }
  let!(:cloud) {
    create(
      :lexeme,
      kind: :word,
      text: "雲橋",
      meanings: {"en" => "cloud bridge", "ru" => "облачный мост"}
    )
  }
  let!(:lamp) { create(:lexeme, kind: :word, text: "燈舟", meanings: {"en" => "lamp boat"}) }

  def deck_for(user, name, lexemes, settings: {"facets" => %w[recognition]})
    Collection.create!(kind: :manual, name:, user:, settings:).tap { |deck| deck.add_lexemes(lexemes.map(&:id)) }
  end

  def group_for(user, name, decks)
    CollectionGroup.create!(user:, name:).tap { |group| group.add_collections(decks.map(&:id)) }
  end

  def link_to_deck(deck) = Decks::Sharing.publish_deck(deck, user: deck.user)

  def legacy_link(deck, expires_at: 30.days.from_now)
    payload = Decks::Snapshot.of_deck(deck)
    DeckShare.create!(
      user: deck.user,
      kind: :deck,
      name: deck.name,
      payload:,
      decks_count: 1,
      cards_count: Decks::Snapshot.cards_in(payload),
      expires_at:
    )
  end

  def share_path_of(share) = "/s/#{share.token}"

  def json_post(path) = post(path, headers: {"Accept" => "application/json"})

  def latest_desk(user = current_user) = Collection.desks_for(user).order(:id).last

  describe "sharing" do
    it "answers the button with one permanent bare link and a toast" do
      deck = deck_for(current_user, "Harbor", [cloud, lamp])

      json_post("/desks/#{deck.id}/share")
      first = response.parsed_body
      json_post("/desks/#{deck.id}/share")

      share = DeckShare.sole
      expect(response).to(have_http_status(:ok))
      expect(response.parsed_body["url"]).to(eq(first["url"]))
      expect(first["url"]).to(eq("http://www.example.com/s/#{share.token}"))
      expect(first["toast"]).to(include(I18n.t("shares.link_copied"), "data-controller=\"toast\""))
      expect(share).to(have_attributes(collection: deck, kind: "deck", name: "Harbor", payload: {}, expires_at: nil))
    end

    it "lands on the list with the link in a field when the page runs without JavaScript" do
      deck = deck_for(current_user, "Harbor", [cloud])

      post("/desks/#{deck.id}/share")

      expect(response).to(redirect_to(deck_shares_path))
      expect(flash[:notice]).to(eq(I18n.t("shares.created")))
      follow_redirect!
      expect(response.body).to(include("value=\"http://www.example.com/s/#{DeckShare.sole.token}\""))
    end

    it "gives one link to a group" do
      group = group_for(current_user, "Evening", [deck_for(current_user, "Harbor", [cloud])])

      2.times { json_post("/groups/#{group.id}/share") }

      expect(DeckShare.sole).to(have_attributes(kind: "group", collection_group: group, name: "Evening"))
    end

    it "makes a new link once the old one was revoked" do
      deck = deck_for(current_user, "Harbor", [cloud])
      old = link_to_deck(deck)
      old.revoke!

      json_post("/desks/#{deck.id}/share")

      fresh = DeckShare.current_for(deck)
      expect(fresh.token).not_to(eq(old.token))
      expect(response.parsed_body["url"]).to(end_with("/s/#{fresh.token}"))
    end

    it "refuses somebody else's deck, with a page or with a toast" do
      deck = deck_for(owner, "Harbor", [cloud])

      post("/desks/#{deck.id}/share")
      expect(response).to(redirect_to(desks_path))
      expect(flash[:alert]).to(eq(I18n.t("shares.missing")))

      json_post("/desks/#{deck.id}/share")
      expect(response).to(have_http_status(:not_found))
      expect(response.parsed_body["toast"]).to(include(I18n.t("shares.missing")))
      expect(DeckShare.count).to(eq(0))
    end

    it "wires the share buttons for copying on the deck list, the deck page and the group page" do
      deck = deck_for(current_user, "Harbor", [cloud])
      group = group_for(current_user, "Evening", [deck])

      [desks_path, my_desk_path(deck), group_path(group)].each do |page|
        get(page)
        expect(response.body).to(include("data-controller=\"share-link\""), page)
      end
    end

    it "shows the author how many people took the link next to the button" do
      deck = deck_for(current_user, "Harbor", [cloud])
      group = group_for(current_user, "Evening", [deck])
      link_to_deck(deck).taken_by!(create(:user), deck_for(create(:user), "Copy", [cloud]))
      Decks::Sharing.publish_group(group, user: current_user)

      get(my_desk_path(deck))
      expect(response.body).to(include(I18n.t("shares.taken_by", count: 1)))

      get(group_path(group))
      expect(response.body).to(include(I18n.t("shares.taken_by", count: 0)))
    end
  end

  describe "opening a link" do
    it "does not know a token nobody made" do
      get("/s/no-such-token")

      expect(response).to(have_http_status(:not_found))
    end

    it "says the author deleted the deck" do
      deck = deck_for(owner, "Harbor", [cloud])
      share = link_to_deck(deck)
      deck.destroy!

      get(share_path_of(share))

      expect(response).to(have_http_status(:gone))
      expect(response.body).to(include(I18n.t("shares.dead.removed_deck"), "Harbor"))
    end

    it "says the author deleted the group" do
      group = group_for(owner, "Evening", [deck_for(owner, "Harbor", [cloud])])
      share = Decks::Sharing.publish_group(group, user: owner)
      group.destroy!

      get(share_path_of(share))

      expect(response).to(have_http_status(:gone))
      expect(response.body).to(include(I18n.t("shares.dead.removed_group")))
    end

    it "says a revoked link no longer works" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))
      share.revoke!

      get(share_path_of(share))

      expect(response).to(have_http_status(:gone))
      expect(response.body).to(include(I18n.t("shares.dead.gone")))
    end

    it "says an expired old link no longer works" do
      share = legacy_link(deck_for(owner, "Harbor", [cloud]), expires_at: 1.minute.ago)

      get(share_path_of(share))

      expect(response).to(have_http_status(:gone))
      expect(response.body).to(include(I18n.t("shares.dead.gone")))
    end

    it "keeps an old snapshot link working until it expires, with what it held then" do
      deck = deck_for(owner, "Harbor", [cloud])
      share = legacy_link(deck)
      deck.add_lexemes([lamp.id])

      get(share_path_of(share))
      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("shares.expires", date: I18n.l(share.expires_at.to_date, format: :long))))

      post(share_path_of(share))
      expect(latest_desk.lexemes.map(&:text)).to(eq(["雲橋"]))
      expect(share.reload.accepted_count).to(eq(1))
    end

    it "sends the author of a live link straight to the deck" do
      deck = deck_for(current_user, "Harbor", [cloud])
      share = link_to_deck(deck)

      get(share_path_of(share))
      expect(response).to(redirect_to(my_desk_path(deck)))

      expect { post(share_path_of(share)) }.not_to(change(Collection, :count))
      expect(response).to(redirect_to(my_desk_path(deck)))
      expect(share.reload.accepted_count).to(eq(0))
    end

    it "sends the author of a group link straight to the group" do
      group = group_for(current_user, "Evening", [deck_for(current_user, "Harbor", [cloud])])
      share = Decks::Sharing.publish_group(group, user: current_user)

      get(share_path_of(share))

      expect(response).to(redirect_to(group_path(group)))
    end

    it "tells the author of an old snapshot link that it is their own" do
      share = legacy_link(deck_for(current_user, "Harbor", [cloud]))

      get(share_path_of(share))

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("shares.mine")))
    end

    it "offers the preview and the copy to someone who never took it" do
      Collection.create!(kind: :manual, name: "Mine", user: current_user).add_lexemes([cloud.id])
      share = link_to_deck(deck_for(owner, "Harbor", [cloud, lamp]))

      get(share_path_of(share))

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("shares.fresh", count: 1), I18n.t("shares.accept_only_new")))
      expect(response.headers["Cache-Control"]).to(include("no-store"))
    end

    it "reminds someone who already took it, with the date and the way to their copy" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))
      post(share_path_of(share))
      copy = latest_desk

      get(share_path_of(share))

      date = I18n.l(Date.current, format: :long)
      expect(response.body).to(include(I18n.t("shares.taken_deck", date:), I18n.t("shares.take_again")))
      expect(response.body).to(include("href=\"#{my_desk_path(copy)}\""))
      expect(response.body).not_to(include(I18n.t("shares.accept")))
    end

    it "treats someone whose copy is gone as a newcomer without counting them twice" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))
      post(share_path_of(share))
      latest_desk.destroy!

      get(share_path_of(share))
      expect(response.body).to(include(I18n.t("shares.accept")))
      expect(response.body).not_to(include(I18n.t("shares.take_again")))

      post(share_path_of(share))
      expect(share.reload.accepted_count).to(eq(1))
      expect(share.acceptances.sole.collection).to(eq(latest_desk))
    end

    it "sends a bare link to the page in the reader's own language" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))
      current_user.update_column(:locale, "ru")

      raw_get("/s/#{share.token}")

      expect(response).to(redirect_to("/ru/s/#{share.token}"))
    end
  end

  describe "a guest", :no_auth do
    let(:hidden) { create(:lexeme, kind: :word, text: "密燈", restricted: true) }

    it "sees what is shared, by whom, and a sample, but never restricted cards" do
      lexemes = [hidden, cloud, lamp] + Array.new(12) { create(:lexeme) }
      share = link_to_deck(deck_for(owner, "Harbor", lexemes))

      get(share_path_of(share))

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(I18n.t("shares.offer_deck", name: "Mei"), "Harbor", "雲橋", "cloud bridge"))
      expect(response.body).not_to(include("Lin", "密燈"))
      expect(response.body).to(include(I18n.t("shares.cards_count", count: 14), I18n.t("shares.sample_more", count: 2)))
      expect(response.body.scan("lang=\"zh-TW\"").size).to(be >= Decks::Preview::SAMPLE)
      expect(response.body).not_to(include(lexemes.last.text))
    end

    it "shows the meaning in the page language only" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud, lamp]))

      in_locale(:ru) { get(share_path_of(share)) }

      expect(response.body).to(include("облачный мост"))
      expect(response.body).not_to(include("lamp boat"))
    end

    it "falls back to someone when the sharer has no name" do
      owner.update_column(:name, "")
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      get(share_path_of(share))

      expect(response.body).to(include(I18n.t("shares.offer_deck", name: I18n.t("common.someone"))))
    end

    it "sees the decks of a group with their sizes" do
      group = group_for(owner, "Evening", [deck_for(owner, "Harbor", [cloud, hidden]), deck_for(owner, "Pier", [lamp])])
      share = Decks::Sharing.publish_group(group, user: owner)

      get(share_path_of(share))

      expect(response.body).to(include(I18n.t("shares.offer_group", name: "Mei"), "Evening", "Harbor", "Pier"))
      expect(response.body).to(include(I18n.t("groups.decks_count", count: 2), I18n.t("shares.cards_count", count: 1)))
    end

    it "gets a page no shared cache keeps and no search engine indexes" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      get(share_path_of(share))

      expect(response.headers["Cache-Control"]).to(eq("no-store"))
      expect(response.headers["X-Robots-Tag"]).to(eq("noindex, nofollow"))
      expect(response.body).to(match(/<meta content="noindex, nofollow" name="robots"/))
    end

    it "sees the dead page too" do
      deck = deck_for(owner, "Harbor", [cloud])
      share = link_to_deck(deck)
      deck.destroy!

      get(share_path_of(share))

      expect(response).to(have_http_status(:gone))
      expect(response.body).to(include(I18n.t("shares.dead.removed_deck"), I18n.t("shares.dead.home")))
    end

    it "is sent from a bare link to the page in their language" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      raw_get("/s/#{share.token}", headers: {"Accept-Language" => "de-DE,de;q=0.9"})

      expect(response).to(redirect_to("/de/s/#{share.token}"))
    end

    it "comes back to the shared page after signing in, and can take it there" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))
      page = "/en/s/#{share.token}"
      get(page)
      sign_in_link = login_path(return_to: page)
      expect(response.body).to(include(CGI.escapeHTML(sign_in_link)))

      get(sign_in_link)
      guest = create(:user)
      OmniAuth.config.test_mode = true
      OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
        provider: "google_oauth2",
        uid: "uid-#{guest.id}",
        info: {email: guest.email, name: guest.name},
        credentials: {token: "t", refresh_token: "r", expires_at: 2.hours.from_now.to_i}
      )
      get("/auth/google_oauth2/callback")

      expect(response).to(redirect_to(page))
    end

    it "is asked to sign in before taking anything" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      expect { post(share_path_of(share)) }.not_to(change(Collection, :count))
      expect(response).to(redirect_to(login_path))
    end

    it "costs a handful of queries however big the group is" do
      decks = Array.new(6) { |index| deck_for(owner, "Deck #{index}", Array.new(5) { create(:lexeme) }) }
      share = Decks::Sharing.publish_group(group_for(owner, "Evening", decks), user: owner)
      get(share_path_of(share))

      report = count_queries { get(share_path_of(share)) }

      expect(report).to(issue_at_most(12))
      expect(report).to(repeat_no_query_more_than(1))
    end
  end

  describe "taking a link" do
    it "gives the deck as it is when the link is opened, and the copy stays as it was taken" do
      deck = deck_for(owner, "Harbor", [cloud])
      share = link_to_deck(deck)
      deck.add_lexemes([lamp.id])
      deck.update!(name: "Harbor Lights")

      post(share_path_of(share))
      copy = latest_desk
      expect(copy.lexemes.map(&:text)).to(contain_exactly("雲橋", "燈舟"))
      expect(copy.name).to(eq("Harbor Lights"))
      expect(share.reload.name).to(eq("Harbor Lights"))

      deck.remove_lexemes([cloud.id])
      expect(copy.reload.lexemes.map(&:text)).to(contain_exactly("雲橋", "燈舟"))
      expect(response).to(redirect_to(my_desk_path(copy)))
    end

    it "counts each person once and remembers the newest copy" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      post(share_path_of(share))
      post(share_path_of(share))

      expect(Collection.desks_for(current_user).count).to(eq(2))
      expect(share.reload.accepted_count).to(eq(1))
      expect(share.acceptances.sole).to(have_attributes(user: current_user, collection: latest_desk))

      sign_in(create(:user))
      post(share_path_of(share))
      expect(share.reload.accepted_count).to(eq(2))
    end

    it "carries the drilled facets across" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      post(share_path_of(share))

      expect(latest_desk.study_facets).to(eq(%w[recognition]))
    end

    it "copies a whole group and remembers the group as the copy" do
      group = group_for(owner, "Evening", [deck_for(owner, "Harbor", [cloud]), deck_for(owner, "Pier", [lamp])])
      share = Decks::Sharing.publish_group(group, user: owner)

      post(share_path_of(share))

      copied = CollectionGroup.owned_by(current_user).sole
      expect(copied.name).to(eq("Evening"))
      expect(copied.collections.map(&:name)).to(contain_exactly("Harbor", "Pier"))
      expect(share.acceptances.sole.collection_group).to(eq(copied))
      expect(response).to(redirect_to(group_path(copied)))
    end

    it "gives what the group holds now, after a deck left it" do
      kept = deck_for(owner, "Harbor", [cloud])
      gone = deck_for(owner, "Pier", [lamp])
      group = group_for(owner, "Evening", [kept, gone])
      share = Decks::Sharing.publish_group(group, user: owner)
      group.remove_collections([gone.id])

      post(share_path_of(share))

      expect(CollectionGroup.owned_by(current_user).sole.collections.map(&:name)).to(eq(["Harbor"]))
    end

    it "copies only what is new when asked to" do
      Collection.create!(kind: :manual, name: "Mine", user: current_user).add_lexemes([cloud.id])
      share = link_to_deck(deck_for(owner, "Harbor", [cloud, lamp]))

      post(share_path_of(share), params: {only_new: 1})

      expect(latest_desk.lexemes.map(&:text)).to(eq(["燈舟"]))
    end

    it "says nothing was copied, and counts nobody, when the recipient already has all of it" do
      Collection.create!(kind: :manual, name: "Mine", user: current_user).add_lexemes([cloud.id])
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      post(share_path_of(share), params: {only_new: 1})

      expect(response).to(redirect_to(desks_path))
      expect(flash[:alert]).to(eq(I18n.t("shares.nothing_copied")))
      expect(share.reload.accepted_count).to(eq(0))
    end

    it "leaves restricted cards out for a recipient without access" do
      hidden = create(:lexeme, kind: :word, text: "密燈", restricted: true)
      share = link_to_deck(deck_for(owner, "Harbor", [cloud, hidden]))

      get(share_path_of(share))
      expect(response.body).to(include(I18n.t("shares.cards_count", count: 1)))
      expect(response.body).not_to(include("密燈"))

      post(share_path_of(share))
      expect(latest_desk.lexemes.map(&:text)).to(eq(["雲橋"]))
    end

    it "keeps restricted cards for a recipient with access" do
      hidden = create(:lexeme, kind: :word, text: "密燈", restricted: true)
      share = link_to_deck(deck_for(owner, "Harbor", [cloud, hidden]))
      reader = create(:user, restricted_content: true)
      sign_in(reader)

      post(share_path_of(share))

      expect(latest_desk(reader).lexemes.map(&:text)).to(contain_exactly("雲橋", "密燈"))
    end

    it "keeps the copies when the author deletes the deck, and the link dies" do
      deck = deck_for(owner, "Harbor", [cloud])
      share = link_to_deck(deck)
      post(share_path_of(share))
      copy = latest_desk

      deck.destroy!

      expect(copy.reload.lexemes.map(&:text)).to(eq(["雲橋"]))
      expect(share.reload.status).to(eq(:removed))
      expect(share.acceptances.sole.collection).to(eq(copy))
      post(share_path_of(share))
      expect(response).to(have_http_status(:gone))
    end

    it "resolves old snapshot links against the rebuilt dictionary" do
      deck = deck_for(owner, "Harbor", [cloud])
      share = legacy_link(deck)

      deck.destroy!
      Lexeme.where(id: cloud.id).delete_all
      rebuilt = create(:lexeme, kind: :word, text: "雲橋")

      post(share_path_of(share))

      expect(latest_desk.lexeme_ids).to(eq([rebuilt.id]))
    end
  end

  describe "the list of links" do
    it "lists the author's working links with their state and how many people took them" do
      live = link_to_deck(deck_for(current_user, "Still shared", [cloud]))
      live.taken_by!(owner, deck_for(owner, "Copy", [cloud]))
      legacy_link(deck_for(current_user, "Old snapshot", [cloud]))
      link_to_deck(deck_for(current_user, "Taken back", [lamp])).revoke!
      legacy_link(deck_for(current_user, "Run out", [lamp]), expires_at: 1.day.ago)
      removed = deck_for(current_user, "Deleted", [lamp])
      link_to_deck(removed)
      removed.destroy!
      link_to_deck(deck_for(owner, "Somebody else's", [cloud]))

      get("/shares")

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include("Still shared", "Old snapshot", I18n.t("shares.live")))
      expect(response.body).to(include(I18n.t("shares.taken_by", count: 1), "http://www.example.com/s/#{live.token}"))
      expect(response.body).not_to(include("Taken back", "Run out", "Deleted", "Somebody else"))
    end

    it "lets only the author revoke" do
      share = link_to_deck(deck_for(owner, "Harbor", [cloud]))

      delete("/shares/#{share.token}")

      expect(response).to(have_http_status(:not_found))
      expect(share.reload).not_to(be_revoked)
    end

    it "lets the author revoke a link, after which it is dead" do
      share = link_to_deck(deck_for(current_user, "Harbor", [cloud]))

      delete("/shares/#{share.token}")

      expect(response).to(redirect_to(deck_shares_path))
      expect(share.reload.status).to(eq(:revoked))
      get(share_path_of(share))
      expect(response).to(have_http_status(:gone))
    end
  end
end

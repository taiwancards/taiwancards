# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Quick add" do
  let!(:word) { create(:lexeme, kind: :word, text: "書", meanings: {"en" => "book"}) }
  let(:stream) { {"Accept" => "text/vnd.turbo-stream.html"} }

  def desk(name, used: nil, owner: @authenticated_user)
    Collection.create!(kind: :manual, name:, user: owner, last_used_at: used)
  end

  it "bootstraps a first desk when the user has none" do
    expect do
      post("/quick_add", params: {lexeme_id: word.id})
    end
      .to(change(Collection.desks_for(@authenticated_user), :count).by(1))

    desk = Collection.desks_for(@authenticated_user).last
    expect(desk.lexemes).to(include(word))
  end

  it "adds to the most recently used desk by default" do
    old = desk("Old", used: 2.days.ago)
    recent = desk("Recent", used: 1.minute.ago)

    post("/quick_add", params: {lexeme_id: word.id})

    expect(recent.reload.lexemes).to(include(word))
    expect(old.reload.lexemes).not_to(include(word))
  end

  it "makes an explicitly chosen desk the default for the next add" do
    desk("Recent", used: 1.minute.ago)
    target = desk("Target", used: 2.days.ago)

    post("/quick_add", params: {lexeme_id: word.id, collection_id: target.id})

    expect(target.reload.lexemes).to(include(word))
    expect(Collection.desks_for(@authenticated_user).recent.first).to(eq(target))
  end

  it "activates the word for study" do
    expect { post("/quick_add", params: {lexeme_id: word.id}) }.to(change(LexemeMemory.active, :count).by_at_least(1))
  end

  it "removes the word from a desk without making that desk the default" do
    recent = desk("Recent", used: 1.minute.ago)
    other = desk("Other", used: 2.days.ago)
    other.add_lexeme(word)

    delete("/quick_add", params: {lexeme_id: word.id, collection_id: other.id})

    expect(other.reload.lexemes).not_to(include(word))
    expect(other.items_count).to(eq(0))
    expect(Collection.desks_for(@authenticated_user).recent.first).to(eq(recent))
  end

  it "never touches another user's desk" do
    foreign = desk("Theirs", owner: create(:user))
    foreign.add_lexeme(word)

    delete("/quick_add", params: {lexeme_id: word.id, collection_id: foreign.id})
    post("/quick_add", params: {lexeme_id: word.id, collection_id: foreign.id})

    expect(foreign.reload.items_count).to(eq(1))
  end

  it "creates a named desk holding the word and makes it the default" do
    desk("Recent", used: 1.minute.ago)

    post("/quick_add", params: {lexeme_id: word.id, new_desk: "  Menu words  "})

    created = Collection.desks_for(@authenticated_user).find_by(name: "Menu words")
    expect(created.lexemes).to(contain_exactly(word))
    expect(Collection.desks_for(@authenticated_user).recent.first).to(eq(created))
  end

  it "puts a desk made from the sheet at the top of the open list" do
    post("/quick_add", params: {lexeme_id: word.id, new_desk: "Fresh"}, headers: stream)

    expect(response.body).to(include("action=\"prepend\" targets=\"[data-desk-sheet-list=&quot;#{word.id}&quot;]\""))
  end

  it "names a new desk automatically when the name is left empty" do
    expect { post("/quick_add", params: {lexeme_id: word.id, new_desk: ""}) }
      .to(change(Collection.desks_for(@authenticated_user), :count).by(1))
  end

  it "reports a full desk instead of pretending the word was added" do
    full = desk("Full", used: 1.minute.ago)
    full.update_column(:items_count, Collection::MAX_ITEMS)

    post("/quick_add", params: {lexeme_id: word.id}, headers: stream)

    expect(full.reload.lexemes).not_to(include(word))
    expect(response.body).to(include(I18n.t("desks.full", limit: Collection::MAX_ITEMS)))
  end

  it "answers a turbo request with the refreshed buttons and a toast" do
    target = desk("Hanzi", used: 1.minute.ago)

    post("/quick_add", params: {lexeme_id: word.id}, headers: stream)

    expect(response.media_type).to(eq("text/vnd.turbo-stream.html"))
    expect(response.body).to(include("targets=\"[data-quick-add=&quot;full-#{word.id}&quot;]\""))
    expect(response.body).to(include("[data-desk-sheet-row=&quot;#{word.id}-#{target.id}&quot;]"))
    expect(response.body).to(include(I18n.t("desks.remove_from", name: target.name)))
    expect(response.body).to(include(I18n.t("desks.quick_added", name: target.name)))
  end

  it "lists the desks holding the word first in the sheet" do
    desk("Fresh", used: 1.minute.ago)
    holder = desk("Holder", used: 3.days.ago)
    holder.add_lexeme(word)

    get("/quick_add/#{word.id}")

    expect(response).to(have_http_status(:ok))
    expect(response.body).to(include("<turbo-frame id=\"desk_sheet\">"))
    expect(response.body.index("Holder")).to(be < response.body.index("Fresh"))
  end

  it "shows the default desk and the other desks on the word page" do
    default = desk("Default", used: 1.minute.ago)
    default.add_lexeme(word)
    desk("Second", used: 2.days.ago).add_lexeme(word)

    get("/dict/#{CGI.escape("書")}")

    expect(response.body).to(include("data-quick-add=\"full-#{word.id}\""))
    expect(response.body).to(include(I18n.t("desks.remove_from", name: "Default")))
    expect(response.body).to(include(I18n.t("desks.also_in", count: 1)))
  end
end

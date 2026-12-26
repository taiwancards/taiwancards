# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe Deploy::ContentPush do
  def schema = "content_push_spec"

  def word_id = 900_001

  def sentence_id = 900_002

  def new_word_id = 900_003

  def user_id = 900_001

  def url(schema: nil)
    config = ActiveRecord::Base.connection_db_config.configuration_hash
    base = "postgres://#{config[:host] || "localhost"}:#{config[:port] || 5432}/#{config[:database]}"
    schema ? "#{base}?options=-c%20search_path%3D#{schema},public" : base
  end

  let(:prod) { Deploy::ContentDiff.connect(url).tap { |c| c.exec("SET client_min_messages = warning") } }
  let(:mirror) { Deploy::ContentDiff.connect(url(schema: schema)) }
  let(:dir) { Dir.mktmpdir }
  let(:output) { StringIO.new }
  let(:data) { instance_double(Deploy::DataEdits, revision: nil, since: nil) }
  let(:push) {
    described_class.new(
      mirror_url: url(schema: schema),
      prod_url: url,
      io: output,
      snapshot: File.join(dir, "snapshot.json"),
      details: File.join(dir, "changes.txt"),
      data:
    )
  }

  before do
    prod.exec("DROP SCHEMA IF EXISTS #{schema} CASCADE; CREATE SCHEMA #{schema}")
    (Deploy::ContentTables.names + %w[settings users]).each do |name|
      prod.exec("CREATE TABLE #{schema}.#{name} (LIKE public.#{name} INCLUDING ALL)")
    end

    prod.exec(
      <<~SQL.squish
        INSERT INTO content_sources (id, name, slug, created_at, updated_at) VALUES (900001, 'Push spec', 'push-spec', now(), now());
        INSERT INTO lexemes (id, kind, text, score, created_at, updated_at) VALUES
          (#{word_id}, 1, 'push-spec-word', 1.5, now(), now()),
          (#{sentence_id}, 2, 'push-spec-sentence', NULL, now(), now());
        INSERT INTO sentence_profiles (lexeme_id, difficulty, created_at, updated_at) VALUES (#{sentence_id}, 3, now(), now());
        INSERT INTO sentence_words (sentence_id, lexeme_id, gdex) VALUES (#{sentence_id}, #{word_id}, 7);
        INSERT INTO settings (data, created_at, updated_at)
          VALUES ('{"local_choice": {"front": "prod"}, "sync_fingerprints": {"x": "1"}}', now(), now());
      SQL
    )
  end

  after do
    prod.exec(
      <<~SQL.squish
        DELETE FROM lexeme_reviews WHERE user_id = #{user_id};
        DELETE FROM lexeme_memories WHERE user_id = #{user_id};
        DELETE FROM collections WHERE user_id = #{user_id};
        DELETE FROM deck_shares WHERE user_id = #{user_id};
        DELETE FROM users WHERE id = #{user_id};
        DELETE FROM sentence_words WHERE lexeme_id >= 900000 OR sentence_id >= 900000;
        DELETE FROM sentence_profiles WHERE lexeme_id >= 900000;
        DELETE FROM lexemes WHERE id >= 900000;
        DELETE FROM content_sources WHERE id >= 900000;
        DELETE FROM settings;
        DROP SCHEMA IF EXISTS #{schema} CASCADE;
      SQL
    )
    prod.close
    mirror.close
    FileUtils.remove_entry(dir)
  end

  def count(connection, table) = connection.exec("SELECT count(*) FROM #{table}").getvalue(0, 0).to_i

  def settings(connection) = JSON.parse(connection.exec("SELECT data FROM settings ORDER BY id LIMIT 1").getvalue(0, 0))

  def flushed(connection)
    connection.exec("SELECT pg_stat_force_next_flush()")
    connection.exec("SELECT 1")
  end

  it "copies the production content, the settings row and the sequences into the mirror and snapshots it" do
    push.refresh

    expect(count(mirror, "lexemes")).to(eq(2))
    expect(count(mirror, "sentence_words")).to(eq(1))
    expect(settings(mirror)).to(eq(settings(prod)))
    expect(JSON.parse(File.read(File.join(dir, "snapshot.json")))).to(include("digests", "stats", "taken_at"))
    expect(push.plan).to(be_empty)
  end

  it "plans exactly what the mirror changed" do
    push.refresh
    mirror.exec(
      <<~SQL.squish
        UPDATE lexemes SET score = 42 WHERE id = #{word_id};
        INSERT INTO lexemes (id, kind, text, created_at, updated_at) VALUES (#{new_word_id}, 1, 'push-spec-new', now(), now());
        DELETE FROM sentence_words WHERE sentence_id = #{sentence_id};
      SQL
    )

    report = push.plan
    by_name = report.plans.index_by { |plan| plan.table.name }

    expect(by_name["lexemes"].updates).to(eq([[word_id]]))
    expect(by_name["lexemes"].inserts).to(eq([[new_word_id]]))
    expect(by_name["sentence_words"].deletes).to(eq([[sentence_id, word_id]]))
    expect(report.cascade).to(be_empty)
  end

  it "pushes the plan, merges the fingerprints and leaves the other production settings alone" do
    push.refresh
    mirror.exec(
      <<~SQL.squish
        UPDATE lexemes SET score = 42 WHERE id = #{word_id};
        INSERT INTO lexemes (id, kind, text, created_at, updated_at) VALUES (#{new_word_id}, 1, 'push-spec-new', now(), now());
        DELETE FROM sentence_words WHERE sentence_id = #{sentence_id};
        UPDATE settings SET data = '{"local_choice": {"front": "mirror"}, "sync_fingerprints": {"x": "2"}, "profile_vocabulary": "v2"}';
      SQL
    )

    push.push

    expect(prod.exec("SELECT score FROM lexemes WHERE id = #{word_id}").getvalue(0, 0)).to(eq("42"))
    expect(count(prod, "lexemes")).to(eq(3))
    expect(count(prod, "sentence_words")).to(eq(0))
    expect(settings(prod)).to(
      eq("local_choice" => {"front" => "prod"}, "sync_fingerprints" => {"x" => "2"}, "profile_vocabulary" => "v2")
    )
    expect(push.plan).to(be_empty)
  end

  it "hands the fingerprints over even when the content is the same, so the release does not count it again" do
    push.refresh
    mirror.exec("UPDATE settings SET data = data || '{\"sync_fingerprints\": {\"x\": \"2\"}}'")

    expect(push.push).to(be_empty)
    expect(settings(prod)).to(eq("local_choice" => {"front" => "prod"}, "sync_fingerprints" => {"x" => "2"}))
  end

  context("with a translation that changed on the mirror") do
    before do
      push.refresh
      mirror.exec(
        <<~SQL.squish
          UPDATE lexemes SET meanings = '{"en": "older text"}', score = 42 WHERE id = #{word_id};
        SQL
      )
    end

    def edits(diff) = Deploy::DataEdits::Edits.new(diff)

    def shown
      report = push.plan
      output.truncate(0)
      push.review(report).tap { |review| push.print(report, review) }
    end

    it "calls it unexpected when no data file was edited for it" do
      allow(data).to(receive(:since).and_return(edits("+  \"other\": \"text\"\n")))

      expect(shown).to(be_suspicious)
      expect(output.string).to(include("✗ translations", "1 unexpected", "do not come from an edit"))
      expect(File.read(File.join(dir, "changes.txt"))).to(include("! push-spec-word (en) — → older text"))
    end

    it "accepts it when the new text or the word stands in an edited line" do
      ["+  \"en\": \"older text\"\n", "+push-spec-word\n"].each do |diff|
        allow(data).to(receive(:since).and_return(edits(diff)))

        expect(shown).not_to(be_suspicious)
        expect(output.string).to(include("· translations", "✓ every change comes from an edit"))
      end
    end

    it "only shows it on the first push, and leaves a revision for the next one" do
      expect(shown).not_to(be_suspicious)
      expect(output.string).to(include("nothing to compare with"))

      allow(data).to(receive(:revision).and_return("abc"))
      push.push
      expect(settings(prod)).to(include("data_revision" => "abc"))
    end
  end

  it "says in one line that nothing a learner reads has changed" do
    push.refresh
    mirror.exec("UPDATE lexemes SET score = 42 WHERE id = #{word_id}")
    report = push.plan
    push.print(report, push.review(report))

    expect(output.string).to(include("✓ no translation, reading, part of speech, level or word changes"))
  end

  it "expects a sentence to go when it stands on the list of rejected ones" do
    push.refresh
    text = mirror.exec("SELECT text FROM lexemes WHERE id = #{sentence_id}").getvalue(0, 0)
    mirror.exec("DELETE FROM lexemes WHERE id = #{sentence_id}")
    allow(data).to(receive(:since).and_return(Deploy::DataEdits::Edits.new("+other\n")))

    expect(push.review(push.plan)).to(be_suspicious)

    allow(Huayu::SentenceRejectStore).to(receive(:texts).and_return(Set[text]))
    expect(push.review(push.plan)).not_to(be_suspicious)
  end

  it "expects a definition to lose the marks of its dictionary" do
    push.refresh
    allow(data).to(receive(:since).and_return(Deploy::DataEdits::Edits.new("+other\n")))
    review = push.review(push.plan)
    allow(review).to(
      receive(:changes).and_return(
        [Deploy::ContentReview::Change.new(kind: "translations", text: "便當", field: "gloss_zh", before: "飯盒。§日べんとう",
                                           after: "飯盒。")]
      )
    )

    expect(review).not_to(be_suspicious)
  end

  it "moves a row to its new parent before the old parent is deleted" do
    push.refresh
    mirror.exec(
      <<~SQL.squish
        INSERT INTO lexemes (id, kind, text, created_at, updated_at) VALUES (#{new_word_id}, 2, 'push-spec-new', now(), now());
        UPDATE sentence_profiles SET lexeme_id = #{new_word_id} WHERE lexeme_id = #{sentence_id};
        DELETE FROM sentence_words WHERE sentence_id = #{sentence_id};
        DELETE FROM lexemes WHERE id = #{sentence_id};
      SQL
    )

    report = push.plan
    profiles = report.plans.find { |plan| plan.table.name == "sentence_profiles" }
    expect(profiles.updates).to(be_empty)
    expect(profiles.deletes).to(eq(profiles.inserts))

    push.push

    expect(prod.exec("SELECT lexeme_id FROM sentence_profiles WHERE lexeme_id >= 900000").column_values(0)).to(
      eq([new_word_id.to_s])
    )
    expect(prod.exec("SELECT count(*) FROM lexemes WHERE id = #{sentence_id}").getvalue(0, 0)).to(eq("0"))
    expect(push.plan).to(be_empty)
  end

  it "refuses when production changed after the snapshot" do
    push.refresh
    prod.exec("UPDATE lexemes SET score = 9 WHERE id = #{word_id}")

    expect { push.plan }.to(raise_error(described_class::Refused, /production changed.*lexemes/))
  end

  it "refuses when the mirror run wrote a table it does not carry" do
    push.refresh
    mirror.exec(
      "INSERT INTO users (id, email, password_digest, created_at, updated_at) VALUES (1, 'stray@example.test', 'x', now(), now())"
    )
    flushed(mirror)

    expect { push.plan }.to(raise_error(described_class::Refused, /wrote to users/))
  end

  it "accepts a mirror run that only deleted study rows along with the lexemes it removed" do
    prod.exec("CREATE TABLE #{schema}.lexeme_memories (LIKE public.lexeme_memories INCLUDING ALL)")
    mirror.exec(
      "INSERT INTO lexeme_memories (lexeme_id, user_id, created_at, updated_at) VALUES (#{word_id}, NULL, now(), now())"
    )
    flushed(mirror)
    push.refresh
    mirror.exec(
      "DELETE FROM lexeme_memories WHERE lexeme_id = #{word_id}; " \
        "DELETE FROM sentence_words WHERE lexeme_id = #{word_id}; DELETE FROM lexemes WHERE id = #{word_id}"
    )
    flushed(mirror)

    expect(push.plan.deleted_lexemes.flatten.map(&:to_i)).to(eq([word_id]))
  end

  it "still refuses a mirror run that added study rows" do
    prod.exec("CREATE TABLE #{schema}.lexeme_memories (LIKE public.lexeme_memories INCLUDING ALL)")
    push.refresh
    mirror.exec(
      "INSERT INTO lexeme_memories (lexeme_id, user_id, created_at, updated_at) VALUES (#{word_id}, NULL, now(), now())"
    )
    flushed(mirror)

    expect { push.plan }.to(raise_error(described_class::Refused, /wrote to lexeme_memories/))
  end

  it "drops a studied lexeme without a trace in study history or decks" do
    push.refresh
    prod.exec(
      <<~SQL.squish
        INSERT INTO users (id, email, password_digest, created_at, updated_at) VALUES (#{user_id}, 'push-spec@example.test', 'x', now(), now());
        INSERT INTO lexeme_memories (id, lexeme_id, user_id, created_at, updated_at) VALUES (900001, #{word_id}, #{user_id}, now(), now());
        INSERT INTO lexeme_reviews (lexeme_id, lexeme_memory_id, user_id, rating, reviewed_at, reviewed_on)
          VALUES (#{word_id}, 900001, #{user_id}, 3, now(), current_date);
        INSERT INTO collections (id, user_id, name, items_count, created_at, updated_at) VALUES (900001, #{user_id}, 'Mine', 1, now(), now());
        INSERT INTO collection_items (collection_id, lexeme_id, position) VALUES (900001, #{word_id}, 1);
        INSERT INTO deck_shares (user_id, token, name, cards_count, payload, created_at, updated_at)
          VALUES (#{user_id}, 'push-spec-share', 'Mine', 1,
            '{"v": 1, "decks": [{"name": "Mine", "items": [["word", "push-spec-word"]]}]}', now(), now());
      SQL
    )
    mirror.exec("DELETE FROM sentence_words WHERE lexeme_id = #{word_id}; DELETE FROM lexemes WHERE id = #{word_id}")
    flushed(mirror)

    push.push(cascade: true)

    expect(count(prod, "lexeme_reviews WHERE user_id = #{user_id}")).to(eq(0))
    expect(prod.exec("SELECT items_count FROM collections WHERE id = 900001").getvalue(0, 0)).to(eq("0"))
    share = prod.exec("SELECT payload, cards_count FROM deck_shares WHERE token = 'push-spec-share'").first
    expect(JSON.parse(share["payload"])["decks"].first["items"]).to(eq([]))
    expect(share["cards_count"]).to(eq("0"))
    expect(count(prod, "lexeme_memories")).to(eq(0))
  end

  it "refuses to drop a lexeme users still study unless told to cascade, then removes their rows too" do
    push.refresh
    prod.exec(
      <<~SQL.squish
        INSERT INTO users (id, email, password_digest, created_at, updated_at) VALUES (#{user_id}, 'push-spec@example.test', 'x', now(), now());
        INSERT INTO lexeme_memories (lexeme_id, user_id, created_at, updated_at) VALUES (#{word_id}, #{user_id}, now(), now());
      SQL
    )
    mirror.exec("DELETE FROM sentence_words WHERE lexeme_id = #{word_id}; DELETE FROM lexemes WHERE id = #{word_id}")
    flushed(mirror)

    expect { push.plan }.to(raise_error(described_class::Refused, /referenced by lexeme_memories/))

    push.push(cascade: true)

    expect(count(prod, "lexeme_memories")).to(eq(0))
    expect(prod.exec("SELECT count(*) FROM lexemes WHERE id = #{word_id}").getvalue(0, 0)).to(eq("0"))
  end
end

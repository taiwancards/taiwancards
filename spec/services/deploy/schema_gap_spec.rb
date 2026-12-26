# frozen_string_literal: true

require "rails_helper"

RSpec.describe Deploy::SchemaGap do
  def connect(schema)
    config = ActiveRecord::Base.connection_db_config.configuration_hash
    PG.connect(host: config[:host] || "localhost", port: config[:port] || 5432, dbname: config[:database]).tap do |c|
      c.exec("SET client_min_messages = warning")
      c.exec("DROP SCHEMA IF EXISTS #{schema} CASCADE; CREATE SCHEMA #{schema}; SET search_path TO #{schema}")
      c.exec("CREATE TABLE lexemes (id bigint NOT NULL, text varchar)")
      c.exec("CREATE TABLE users (id bigint NOT NULL, name varchar)")
      c.exec("CREATE TABLE schema_migrations (version varchar)")
      c.exec("INSERT INTO schema_migrations VALUES ('1')")
    end
  end

  let(:mirror) { connect("schema_gap_mirror") }
  let(:prod) { connect("schema_gap_prod") }

  after do
    {"schema_gap_mirror" => mirror, "schema_gap_prod" => prod}.each do |schema, connection|
      connection.exec("DROP SCHEMA #{schema} CASCADE")
      connection.close
    end
  end

  def state = described_class.new(mirror:, prod:).state

  def migrate(sql) = mirror.exec("INSERT INTO schema_migrations VALUES ('2'); #{sql}")

  it "lets the content go when only the tables of learners changed" do
    migrate("ALTER TABLE users ADD COLUMN pace integer")

    expect(state).to(eq(:same))
  end

  it "asks for the migration first when the content got a new column" do
    migrate("ALTER TABLE lexemes ADD COLUMN tone integer")

    expect(state).to(eq(:ahead))
  end

  it "refuses when a pending migration takes away something the live site reads" do
    migrate("ALTER TABLE lexemes ADD COLUMN tone integer; ALTER TABLE users DROP COLUMN name")

    expect(state).to(eq(:conflict))
  end

  it "refuses a new column the live site would not know to fill" do
    migrate("ALTER TABLE lexemes ADD COLUMN tone integer NOT NULL")

    expect(state).to(eq(:conflict))
  end

  it "wants a new mirror when the difference does not come from a migration" do
    mirror.exec("ALTER TABLE lexemes ADD COLUMN tone integer")

    expect(state).to(eq(:stale))
  end
end

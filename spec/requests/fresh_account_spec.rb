# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Coming back after the account was deleted" do
  def google_as(email, uid)
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid: uid,
      info: {email: email, name: "Returner"},
      credentials: {token: "t", refresh_token: "r", expires_at: 2.hours.from_now.to_i}
    )
    get("/auth/google_oauth2/callback")
  end

  it "drops the cookies of the account that is gone before anything else happens", :no_auth do
    victim = sign_in(create(:user, google_uid: "returner", google_email: "returner@example.com"))
    cookies[ZhuyinHelper::READINGS_COOKIE] = "off"
    cookies[:locale] = "ru"
    victim.destroy!

    get("/en/desk")

    expect(cookies[:user_id]).to(be_blank)
    expect(cookies[ZhuyinHelper::READINGS_COOKIE]).to(be_blank)
    expect(cookies[:locale]).to(be_blank)
  end

  it "treats the second registration as a first one", :no_auth do
    victim = create(:user, google_uid: "returner", google_email: "returner@example.com")
    victim.destroy!

    google_as("returner@example.com", "returner")

    fresh = User.find_by(google_uid: "returner")
    expect(fresh).to(be_present)
    expect(fresh.id).not_to(eq(victim.id))
    expect(flash[:notice]).to(eq(I18n.t("auth.signed_up")))
    expect(response).to(redirect_to(desk_path))
  end

  it "starts that account with an empty history", :no_auth do
    create(:user, google_uid: "returner", google_email: "returner@example.com").destroy!

    google_as("returner@example.com", "returner")
    fresh = User.find_by(google_uid: "returner")

    expect(fresh.prefs.keys.grep(/practice_runs|goal/)).to(be_empty)
    expect(fresh.lexeme_memories).to(be_empty)
  end

  it "asks the browser to forget what it kept outside the cookies", :no_auth do
    create(:user, google_uid: "returner", google_email: "returner@example.com").destroy!

    google_as("returner@example.com", "returner")
    follow_redirect!

    expect(response.body).to(include("data-controller=\"local-reset\""))
  end

  it "leaves a returning account that was never deleted alone", :no_auth do
    create(:user, google_uid: "steady", google_email: "steady@example.com")

    google_as("steady@example.com", "steady")
    follow_redirect!

    expect(response.body).not_to(include("data-controller=\"local-reset\""))
  end

  describe "the keys kept in the browser" do
    def sources = Rails.root.glob("app/javascript/**/*.js").to_h { |file| [file, file.read] }

    def constants(text) = text.scan(/const\s+([A-Z_]+)\s*=\s*"([^"]+)"/).to_h

    def constant(name, file)
      own = constants(sources[file])[name]
      return own if own

      found = sources.values.filter_map { |text| constants(text)[name] }.uniq
      found.first if found.one?
    end

    def builders
      sources
        .values
        .flat_map { |text|
          text
            .scan(/(?:const\s+(\w+)\s*=\s*\([^)]*\)\s*=>|function\s+(\w+)\s*\([^)]*\)\s*\{\s*return)\s*`([^`$]*)\$\{/)
            .map { |arrow, named, prefix| [arrow || named, prefix] }
        }
        .to_h
    end

    def writers
      sources.flat_map { |file, text|
        text.enum_for(:scan, /\.setItem\(\s*([a-z]\w*)\s*,/).filter_map {
          param = Regexp.last_match(1)
          name, first = text[0...Regexp.last_match.begin(0)].scan(/function\s+(\w+)\s*\(\s*(\w+)/).last
          {name:, param:, file:} if first == param
        }
      }
    end

    def writer_in_scope?(writer, file, text)
      return true if writer[:file] == file

      module_name = writer[:file].basename(".js").to_s
      text.match?(/import\s*\{[^}]*\b#{writer[:name]}\b[^}]*\}\s*from\s*"[^"]*\b#{module_name}"/)
    end

    def arguments
      sources.flat_map { |file, text|
        direct = text.scan(/\.setItem\(\s*([^,]+?)\s*,/).flatten
        wrapped = writers.select { |writer| writer_in_scope?(writer, file, text) }.flat_map { |writer|
          text.scan(/(?<![.\w])#{writer[:name]}\(\s*([^,]+?)\s*,/).flatten - [writer[:param]]
        }
        (direct + wrapped).map { |argument| [argument, file] }
      }
    end

    def resolve(argument, file)
      case argument
      when /\A"([^"]+)"\z/
        [:key, Regexp.last_match(1)]
      when /\A([A-Z_]+)\z/
        constant(Regexp.last_match(1), file)&.then { [:key, _1] }
      when /\A([A-Z_]+)\s*\+/
        constant(Regexp.last_match(1), file)&.then { [:prefix, _1] }
      when /\A`([^`$]*)\$\{/
        [:prefix, Regexp.last_match(1)]
      when /\A(\w+)\(/
        builders[Regexp.last_match(1)]&.then { [:prefix, _1] }
      end
    end

    def parameters = writers.map { |writer| writer[:param] }

    def written
      arguments
        .reject { |argument, _| parameters.include?(argument) }
        .map { |argument, file|
          resolve(argument, file) || [:unknown, "#{argument} in #{file.relative_path_from(Rails.root)}"]
        }
        .uniq
    end

    def reset = Rails.root.join("app/javascript/controllers/local_reset_controller.js").read

    def cleared(list) = reset[/const #{list} = \[(.*?)\]/m, 1].to_s.scan(/"([^"]+)"/).flatten

    def cleared?(kind, key)
      prefixes = cleared("PREFIXES")
      return prefixes.any? { |prefix| key.start_with?(prefix) } if kind == :prefix

      cleared("KEYS").include?(key) || prefixes.any? { |prefix| key.start_with?(prefix) }
    end

    def handovers = %w[exams.pending doors.pending]

    it "can tell which key every write goes to" do
      expect(written.select { |kind, _| kind == :unknown }.map(&:last)).to(be_empty)
    end

    it "sees keys built from a prefix or written through a helper" do
      expect(written).to(
        include([:key, "exams.history"], [:prefix, "exams.attempt."], [:prefix, "layers."], [:key, "audio.rate"])
      )
    end

    it "clears every key the app writes, with none left behind" do
      kept = written.reject { |kind, key| kind == :unknown || handovers.include?(key) || cleared?(kind, key) }

      expect(kept).to(be_empty, "#{kept.map(&:last).join(", ")} survive a fresh registration")
    end

    it "clears the answers each course lesson keeps under its own key" do
      lesson_key = Rails.root.join("app/views/course/show.html.slim").read[/data-lesson-store=\("([^#"]+)#\{/, 1]

      expect(lesson_key).to(be_present)
      expect(cleared?(:prefix, lesson_key)).to(be(true))
    end

    it "clears the keys of the tab as well as those of the browser" do
      expect(reset).to(include("localStorage", "sessionStorage"))
    end

    it "leaves a guest's unsent work for the account that signs up to collect" do
      handovers.each do |key|
        expect(written).to(include([:key, key]))
        expect(cleared?(:key, key)).to(be(false), "#{key} would be wiped before its hand-over")
      end
    end
  end
end

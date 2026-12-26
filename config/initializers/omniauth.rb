# frozen_string_literal: true

Rails.application.config.middleware.use(OmniAuth::Builder) do
  provider(
    :google_oauth2,
    ENV.fetch("GOOGLE_OAUTH_CLIENT_ID", nil),
    ENV.fetch("GOOGLE_OAUTH_CLIENT_SECRET", nil),
    scope: "email,profile",
    access_type: "online"
  )
end

token_check = OmniAuth.config.request_validation_phase

OmniAuth.config.request_validation_phase = -> (env) do
  token_check.call(env) unless env["HTTP_SEC_FETCH_SITE"] == "same-origin"
end

OmniAuth.config.allowed_request_methods = %i[post]
OmniAuth.config.silence_get_warning = true
OmniAuth.config.on_failure = -> (env) { Accounts::OauthFailure.call(env) }
OmniAuth.config.logger = Rails.logger

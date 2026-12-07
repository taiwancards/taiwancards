# frozen_string_literal: true

RSpec.configure do |config|
  config.before { allow(Google::GrantRevocation).to(receive(:call).and_return(false)) }
end

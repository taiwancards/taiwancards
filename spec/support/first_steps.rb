# frozen_string_literal: true

RSpec.configure do |config|
  config.before(:each, :past_first_steps) do
    allow_any_instance_of(Learn::FirstSteps).to(receive(:current).and_return(:return))
  end
end

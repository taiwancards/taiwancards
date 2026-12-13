# frozen_string_literal: true

namespace(:research) do
  desc("Print every research participant with their ratings as JSON lines")
  task(export: :environment) do
    Research::Export.new.call
  end

  desc("Print the names to list in the research acknowledgments")
  task(credits: :environment) do
    ResearchContact.credits.each { |name| puts(name) }
  end

  desc("Print the e-mail addresses that asked for the research results")
  task(recipients: :environment) do
    ResearchContact.recipients.each { |email| puts(email) }
  end
end

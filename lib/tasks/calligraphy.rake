# frozen_string_literal: true

namespace(:calligraphy) do
  desc("Turn the source files listed in MANIFEST into the hosted images and documents, and write the table of their names to NAMES")
  task(:assets, %i[manifest names] => :environment) do |_task, arguments|
    abort("calligraphy: give MANIFEST and NAMES") if arguments.to_a.size < 2

    names = Huayu::CalligraphyAssets.new(sources: Huayu::CalligraphyAssets.read(arguments[:manifest])).call
    SharedAssets.forget_stamps!

    target = Pathname(arguments[:names]).expand_path
    target.dirname.mkpath
    target.write("#{JSON.pretty_generate(names)}\n")
    puts("calligraphy: #{names.size} sources in #{SharedAssets.directory(Huayu::Calligraphy::MOUNT)}, names in #{target}")
    puts("calligraphy: upload with bin/distribute assets")
  rescue Huayu::CalligraphyAssets::Refused => e
    abort("calligraphy: #{e.message}")
  end
end

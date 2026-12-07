# frozen_string_literal: true

require "rails_helper"

RSpec.describe "mood particle data" do
  let(:entries) { JSON.parse(Huayu::ParticleImporter::PATH.read) }
  let(:simplified) { TWFilter::Tables.set("simplified_only.txt") }

  it "leaves no entry behind" do
    importer = Huayu::ParticleImporter.new
    skipped = entries.reject { |entry| importer.send(:valid?, entry) }

    expect(skipped.map { |entry| entry["text"] }).to(be_empty)
  end

  it "ranks them from one with no gaps and no ties" do
    expect(entries.map { |entry| entry["rank"] }.sort).to(eq((1..entries.length).to_a))
  end

  let(:guide) { JSON.parse(Zhuci::Guide::DATA.path.read) }
  let(:owners) { entries + guide["pointers"] }

  it "keeps every headword and every spelling it can be looked up by distinct" do
    spellings = owners.flat_map { |owner|
      [owner["text"], *Array(owner["variants"]).flat_map { |row| Zhuci::Finder.forms(row) }]
    }

    expect(spellings.tally.select { |_, count| count > 1 }).to(be_empty)
  end

  it "says for every spelling where it is written and whether a learner should write it" do
    thin = owners.flat_map { |owner|
      Array(owner["variants"]).filter_map { |row|
        complete = Locales::STORED.all? { |code| row["where_#{code}"].to_s.present? && row[code].to_s.present? } &&
          [true, false].include?(row["write"]) &&
          [true, false].include?(row["chat"])
        "#{owner["text"]}: #{row["text"]}" unless complete
      }
    }

    expect(thin).to(be_empty)
  end

  it "gives every spelling with a zhuyin of its own the pinyin to match" do
    thin = entries.flat_map { |entry|
      Array(entry["variants"]).filter_map { |row|
        next if row["zhuyin"].blank?

        "#{entry["text"]}: #{row["text"]}" if row["pinyin"].blank? || row["zhuyin"].split.size != row["text"].length
      }
    }

    expect(thin).to(be_empty)
  end

  it "fills every chat-table column from the three spelling families" do
    chat = owners.flat_map { |owner| Array(owner["variants"]).select { |row| row["chat"] } }
    forms = chat.flat_map { |row| row["text"].split(Zhuci::Guide::SEPARATOR) }

    expect(forms.grep(Zhuci::Guide::ZHUYIN)).to(include("ㄇ", "ㄚ", "ㄛ", "ㄌ", "ㄉ", "ㄅ", "ㄋ", "ㄟ", "ㄝ"))
    expect(forms.grep(Zhuci::Guide::LATIN)).to(include("der", "R"))
    expect(forms).to(
      include("惹", "阿", "喇", "滴", "歐", "勒", "厚", "吼", "嚕", "咩", "嘛", "誒", "呦", "噢")
    )
  end

  it "points the guide's clusters, tags and notes only at entries, uses and lessons that exist" do
    senses = entries.to_h { |entry| [entry["text"], entry["senses"].map { |sense| sense["key"] }] }
    dangling = guide["clusters"].filter_map { |row|
      unless senses.key?(row["entry"]) && (row["sense"].nil? || senses[row["entry"]].include?(row["sense"]))
        "#{row["text"]} → #{row["entry"]}##{row["sense"]}"
      end
    }
    guide["sections"].each do |section|
      Array(section["rows"]).each do |row|
        if row["entry"]
          unless senses.fetch(row["entry"], []).include?(row["sense"])
            dangling << "#{row["forms"]} → #{row["entry"]}##{row["sense"]}"
          end
        end

        if row["lesson"] && Huayu::GrammarLessons.find(row["lesson"]).nil?
          dangling << "#{row["forms"]} → #{row["lesson"]}"
        end

        if row["anchor"] && guide["sections"].none? { |other| other["key"] == row["anchor"] }
          dangling << "#{row["forms"]} → ##{row["anchor"]}"
        end
      end
    end

    guide["pointers"].each do |pointer|
      dangling += pointer["lessons"].reject { |slug| Huayu::GrammarLessons.find(slug) }.map { |slug|
        "了 → #{slug}"
      }
    end

    expect(dangling).to(be_empty)
  end

  it "writes every general section, cluster gloss and note in every language" do
    expect(guide["sections"].map { |section| section["key"] })
      .to(eq(%w[stacking lengthening doubling sentence_initial chat_spellings question_tags not_particles not_taiwan]))
    thin = Locales::STORED.flat_map { |code|
      guide["sections"].filter_map { |section|
        bodies = Array(section["body_#{code}"])
        rows = Array(section["rows"])
        if (bodies.empty? && rows.empty?) || bodies.any?(&:blank?) || rows.any? { |row| row["text_#{code}"].blank? }
          "#{section["key"]} #{code}"
        end
      } +
        guide["clusters"].filter_map { |row| "#{row["text"]} #{code}" if row["gloss_#{code}"].blank? } +
        guide["pointers"].filter_map { |row| "#{row["text"]} #{code}" if row["summary_#{code}"].blank? }
    }

    expect(thin).to(be_empty)
  end

  it "keeps the guide in traditional characters used in Taiwan" do
    found = mandarin_of(guide).each_char.select { |char| simplified.include?(char) }.uniq

    expect(found).to(be_empty)
  end

  it "writes every language for the summary, the force and the body" do
    incomplete = entries.reject { |entry|
      Locales::STORED.all? { |code|
        entry["summary_#{code}"].to_s.present? && entry["force_#{code}"].to_s.present? && entry["body_#{code}"].present?
      }
    }

    expect(incomplete.map { |entry| entry["text"] }).to(be_empty)
  end

  it "translates and annotates every example in every language" do
    thin = entries.flat_map { |entry|
      Array(entry["examples"]).filter_map { |row|
        unless ["zh", *Locales::STORED, *Locales::STORED.map { |code| "note_#{code}" }].all? { |field|
            row[field].to_s.present?
          }
          "#{entry["text"]}: #{row["zh"]}"
        end
      }
    }

    expect(thin).to(be_empty)
  end

  it "splits every entry into senses titled and explained in every language" do
    thin = entries.flat_map { |entry|
      senses = Array(entry["senses"])
      next ["#{entry["text"]}: no senses"] if senses.empty?

      senses.filter_map { |sense|
        fields = Locales::STORED.flat_map { |code| ["title_#{code}", "gist_#{code}"] }
        unless sense["key"].present? && fields.all? { |field| sense[field].to_s.present? }
          "#{entry["text"]}: #{sense["key"]}"
        end
      }
    }

    expect(thin).to(be_empty)
    expect(entries.reject { |entry| entry["senses"].map { |sense| sense["key"] }.uniq.size == entry["senses"].size })
      .to(be_empty)
  end

  it "files every example under a sense of its own entry" do
    stray = entries.flat_map { |entry|
      keys = entry["senses"].map { |sense| sense["key"] }
      Array(entry["examples"]).reject { |row| keys.include?(row["sense"]) }.map { |row|
        "#{entry["text"]}: #{row["zh"]}"
      }
    }

    expect(stray).to(be_empty)
  end

  it "shows a pool sentence as it is stored, with at most its closing punctuation supplied" do
    rejected = Huayu::SentenceRejectStore.texts
    wrong = entries.flat_map { |entry|
      Array(entry["examples"]).filter_map { |row|
        sentence = row["sentence"]
        next if sentence.nil?

        tail = row["zh"].to_s.delete_prefix(sentence)
        fine = sentence.present? &&
          row["zh"].to_s.start_with?(sentence) &&
          tail.match?(/\A(?:[。！？～]|……)?\z/)
        "#{entry["text"]}: #{row["zh"]}" unless fine && !rejected.include?(sentence)
      }
    }

    expect(wrong).to(be_empty)
  end

  it "links senses only to grammar lessons that exist" do
    dangling = entries.flat_map { |entry|
      entry["senses"].flat_map { |sense|
        Array(sense["lessons"]).reject { |slug| Huayu::GrammarLessons.find(slug) }.map { |slug|
          "#{entry["text"]} #{sense["key"]} → #{slug}"
        }
      }
    }

    expect(dangling).to(be_empty)
  end

  def mandarin_of(node)
    case node
    when Hash
      node
        .map { |key, value|
          japanese = key == "ja" || key.end_with?("_ja")
          japanese ? value.to_json.scan(HanScript::MARKED).join : mandarin_of(value)
        }
        .join
    when Array
      node.map { |value| mandarin_of(value) }.join
    else
      node.to_s
    end
  end

  it "holds only traditional characters used in Taiwan" do
    offenders = entries.filter_map { |entry|
      found = mandarin_of(entry).each_char.select { |char| simplified.include?(char) }.uniq
      "#{entry["text"]}: #{found.join}" if found.any?
    }

    expect(offenders).to(be_empty)
  end

  it "names a family the section knows and every locale can label" do
    entries.each do |entry|
      expect(ZhuciController::FAMILIES).to(include(entry["family"]), entry["text"])
    end

    (ZhuciController::FAMILIES + ["chat"]).each do |family|
      Locales::ALL.each do |locale|
        expect(I18n.exists?("zhuci.families.#{family}", locale)).to(be(true), "#{family} #{locale}")
      end
    end
  end

  it "orders the entries group by group, the way the list page shows them" do
    families = entries.sort_by { |entry| entry["rank"] }.map { |entry| entry["family"] }

    expect(families.chunk_while { |a, b| a == b }.map(&:first)).to(eq(ZhuciController::FAMILIES))
  end

  it "points only at grammar lessons that exist" do
    dangling = entries.filter_map { |entry|
      slug = entry["grammar"].presence
      "#{entry["text"]} → #{slug}" if slug && Huayu::GrammarLessons.find(slug).nil?
    }

    expect(dangling).to(be_empty)
  end
end

# frozen_string_literal: true

require "rails_helper"

RSpec.describe "A second pitch pass for a syllable the first left without a contour" do
  let(:rate) { 22_050 }
  let(:features) { Pronunciation::Acoustic::Features }

  def resonate(samples, hz, bandwidth)
    r = Math.exp(-Math::PI * bandwidth / rate)
    c = 2 * r * Math.cos(2 * Math::PI * hz / rate)
    d = -(r ** 2)
    y1 = 0.0
    y2 = 0.0
    samples.map do |x|
      y = x + (c * y1) + (d * y2)
      y2 = y1
      y1 = y
      y
    end
  end

  def rising_vowel(ms, from:, to:)
    length = (rate * ms / 1000.0).round
    pulses = Array.new(length, 0.0)
    position = 0.0
    while position < length
      pulses[position.to_i] = 1.0
      position += rate / (from + ((to - from) * position / length))
    end

    wave = [[700, 80], [1200, 90], [2600, 120]].reduce(pulses) { |acc, (hz, bandwidth)| resonate(acc, hz, bandwidth) }
    peak = wave.map(&:abs).max
    Array.new((rate * 0.2).round, 0.0) + wave.map { |v| 0.5 * v / peak } + Array.new((rate * 0.2).round, 0.0)
  end

  def silence_first_pass
    allow(DSP::Yin).to(
      receive(:new).and_wrap_original do |original, **options|
        yin = original.call(**options)
        next yin unless options[:voiced_threshold] == DSP::Yin::DEFAULT_VOICED_THRESHOLD

        deaf = double("first pass")
        allow(deaf).to(receive(:call)) do |waveform|
          track = yin.call(waveform)
          DSP::PitchTrack.new(
            f0: Array.new(track.f0.length, 0.0),
            confidence: Array.new(track.confidence.length, 0.0),
            times: track.times,
            hop_seconds: track.hop_seconds
          )
        end

        deaf
      end
    )
  end

  def measure(samples)
    an = features.analyze(samples, rate)
    [an, features.extract(an, features.speech_bounds(an))]
  end

  it "takes the contour from the second pass when the first found no voiced frame" do
    silence_first_pass
    _, row = measure(rising_vowel(400, from: 180.0, to: 240.0))

    expect(row["tone_curve"]).not_to(be_all(&:zero?))
    expect(row["tone_slope"]).to(be > 2.0)
    expect(row["f0_ref_hz"]).to(be_within(30.0).of(210.0))
  end

  it "leaves a syllable with its own contour alone and never runs the second pass" do
    allow(DSP::Yin).to(receive(:new).and_call_original)
    an, row = measure(rising_vowel(400, from: 180.0, to: 240.0))

    expect(row["tone_slope"]).to(be > 2.0)
    expect(an[:second_f0]).to(be_nil)
    expect(DSP::Yin).not_to(
      have_received(:new).with(hash_including(voiced_threshold: features::SECOND_PASS_VOICED_THRESHOLD))
    )
  end

  it "keeps the curve flat when the second pass finds too little voicing either" do
    allow(features).to(
      receive(:second_f0).and_wrap_original { |original, an| Array.new(original.call(an).length, 0.0) }
    )
    silence_first_pass
    _, row = measure(rising_vowel(400, from: 180.0, to: 240.0))

    expect(row["tone_curve"]).to(be_all(&:zero?))
  end
end

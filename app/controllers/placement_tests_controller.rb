# frozen_string_literal: true

class PlacementTestsController < ApplicationController
  GUEST_TEST = :placement_test_id
  DECISIONS = %w[refine keep].freeze

  allow_unauthenticated_access only: %i[show create answer]

  def show
    @test = current_test
    @item = @test.pending.presence if @test&.asking?
    @fresh = @test.nil? || @test.status_applied? || params[:retake].present? || (@test.asking? && @item.nil?)
    @questions = Placement::Intake::QUESTIONS
    remember_return_path(placement_path) if current_user.nil? && @test&.status_finished?
  end

  def create
    answers = intake_answers
    unless Placement::Intake.complete?(answers)
      return redirect_to(placement_path(retake: 1), alert: t("placement.intake.incomplete"))
    end

    owned_tests.unfinished.destroy_all
    @test = PlacementTest.new(user: current_user, status: :in_progress, intake: {"answers" => answers})
    if @test.intake_result.from_zero? && params[:anyway].blank?
      @test.start_from_zero
    else
      @test.advance(bank_for(@test))
    end

    @test.save!
    remember_guest_test(@test) if current_user.nil?
    redirect_to(placement_path)
  end

  def answer
    @test = current_test
    return redirect_to(placement_path) if @test.nil?

    if @test.status_estimated?
      @test.save! if decide(params[:decision].to_s)
    elsif @test.answer(params[:item], params[:choice])
      @test.advance(bank_for(@test))
      @test.save!
    end

    redirect_to(placement_path)
  end

  def apply
    @test = current_test
    return redirect_to(placement_path) unless @test&.status_finished?

    grade = (params[:grade].presence&.to_i || @test.suggested_grade).clamp(0, Placement::Ability::MAX_GRADE)
    result = seed(grade)
    current_user.update!(level: grade.to_s)
    @test.update!(status: :applied, result_grade: grade, seeded_count: result[:seeded])

    redirect_to(placement_path, notice: applied_notice(grade, result))
  end

  private

  def intake_answers
    Placement::Intake::QUESTIONS.keys.index_with { |name| params.dig(:intake, name).to_s }
  end

  def owned_tests
    current_user ? PlacementTest.where(user: current_user) : PlacementTest.guest.where(id: session[GUEST_TEST])
  end

  def current_test
    @current_test ||= owned_tests.order(:created_at, :id).last
  end

  def remember_guest_test(test)
    PlacementTest.sweep_guests
    session[GUEST_TEST] = test.id
  end

  def bank_for(test) = Placement::ItemBank.new(script: test.intake_result.script)

  def decide(decision)
    return false unless DECISIONS.include?(decision)

    decision == "refine" ? @test.refine(bank_for(@test)) : @test.settle
  end

  def seed(grade)
    seeder = Placement::Seeder.new(current_user)
    return seeder.reseat(0, listening: 0) if grade.zero?
    return {seeded: 0, partial: true} unless @test.refined?

    shift = grade - @test.suggested_grade
    seeder.reseat(shifted(@test.side("reading"), shift), listening: shifted(@test.side("listening"), shift))
  end

  def shifted(side, shift) = side.nil? ? 0 : (side + shift).clamp(0, Placement::Ability::MAX_GRADE)

  def applied_notice(grade, result)
    return t("placement.applied_level") if result[:partial] || grade.zero?

    t("placement.applied", count: result[:seeded])
  end
end

# The pilots to choose between for one job, soonest delivery first, and why some of them can't take it.
class PilotChoices
  # spot is where the job would fit in the pilot's plan, or nil if that isn't known.
  # problem is :away, :too_heavy, :too_late or nil.
  Choice = Data.define(:pilot, :spot, :problem, :flying, :scheduled)

  # The block says where the job fits in a pilot's plan. in_time says whether that is soon enough.
  def initialize(pilots, weight: nil, in_time: ->(_spot) { true }, &placement)
    @weight = weight
    @in_time = in_time
    @placement = placement
    flying = Job.in_transit.distinct.pluck(:pilot_id)
    scheduled = Job.scheduled.group(:pilot_id).count
    @choices = pilots.order(:name).map do |pilot|
      spot = placement&.call(pilot) if can_carry?(pilot)
      Choice.new(pilot:, spot:, problem: problem(pilot, spot), flying: flying.include?(pilot.id), scheduled: scheduled.fetch(pilot.id, 0))
    end
  end

  def able
    @able ||= soonest_first(@choices.reject(&:problem))
  end

  # Those who would only be late come first, because they are the closest to being able to.
  def unable
    @unable ||= @choices.select(&:problem).partition { |choice| choice.problem == :too_late }.flat_map { |some| soonest_first(some) }
  end

  def find(pilot_id)
    @choices.find { |choice| choice.pilot.id == pilot_id }
  end

  # Nil unless there is somebody to compare them with.
  def soonest
    able.first if able.many? && able.first.spot
  end

  private

  def can_carry?(pilot)
    @weight.nil? || pilot.can_carry?(@weight)
  end

  def problem(pilot, spot)
    return :away unless pilot.active?
    return :too_heavy unless can_carry?(pilot)

    :too_late if spot && !@in_time.call(spot)
  end

  # By name if we can't tell.
  def soonest_first(choices)
    choices.sort_by { |choice| [choice.spot ? choice.spot.done_at.to_f : 0, choice.pilot.name] }
  end
end

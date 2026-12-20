module Scoring
  # Asks Claude to label the sample and marks the answers. Saves no labels, only the score.
  class RunLabelScore
    class NotReady < StandardError; end

    def initialize(model:)
      @model = model
      @sample = LabelSample.items
      @jobs = Job.where(reference: @sample.map(&:reference))
                 .includes(:customer, :pilot, :notes, :events).index_by(&:reference)
    end

    delegate :size, to: :@sample

    # Jobs whose notes are no longer the ones the answer key was written for.
    def changed_jobs
      @sample.filter_map { |item| item.reference if @jobs[item.reference] && @jobs[item.reference].notes.count { |note| !note.system_note? } != item.notes_count }
    end

    def call
      raise NotReady, "The history isn't loaded. Run rake history:load first." if @jobs.size < size

      truths = @sample.to_h { |item| [item.reference, item.truth] }
      run = LabelScoreRun.create!(
        model: @model, prompt_version: Labelling::Prompt.version, instructions: Labelling::Prompt.instructions, planned_count: size
      )
      Labelling::AskAll.new(model: @model).call(truths.keys.map { |reference| @jobs[reference] }) do |job, reply|
        result = result_for(job, truths[job.reference], reply)
        run.add(result)
        yield result if block_given?
      end
      run
    end

    private

    def result_for(job, truth, reply)
      base = { "reference" => job.reference, "cost_usd" => reply.cost_usd }
      return base.merge("outcome" => "failed", "truth" => truth, "found" => [], "rejected" => 0, "error" => reply.error) if reply.error

      accepted, rejected = reply.events.partition { |event| event["problem"].nil? }
      base.merge(LabelMarker.new(truth).mark(accepted), "rejected" => rejected.size)
    end
  end
end

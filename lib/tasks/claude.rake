namespace :claude do
  choose_model = lambda do |default|
    prices = Rails.configuration.x.claude.prices
    model = ENV["MODEL"].presence || default
    abort "Unknown model: #{model}. Choose from #{prices.keys.join(', ')}." unless prices.key?(model)
    model
  end

  # Every command that spends money goes through here.
  ask_first = lambda do |action, model, estimate|
    print "This #{action} to #{model} and costs #{estimate}. Continue? [y/N] "
    $stdout.flush
    abort "\nNothing was sent." unless $stdin.gets.to_s.strip.casecmp?("y")
  end

  warn_about_notes = lambda do |references|
    puts "Notes were added or are missing on #{references.to_sentence}, which could change the score." if references.any?
  end

  desc "Score Claude on the marked jobs. Spends money, so it asks first. MODEL=... tries another model."
  task score: :environment do
    model = choose_model.call(Rails.configuration.x.claude.model)
    count = Scoring::RunScore.scenarios.size
    past = ScoreRun.where(model:).flat_map(&:results).pluck("cost_usd").compact + Review.where(model:).where.not(cost_usd: nil).pluck(:cost_usd)
    estimate = past.any? ? "about #{Scoring::Report.dollars(past.sum.to_f / past.size * count)}, going by earlier calls" : "an unknown amount, as this model hasn't been used yet"

    warn_about_notes.call(Scoring::RunScore.changed_jobs)
    ask_first.call("makes #{count} calls", model, estimate)

    begin
      run = Scoring::RunScore.new(model:).call { |result| puts Scoring::Report.line(result) }
    rescue Scoring::RunScore::NotReady => e
      abort e.message
    end

    puts "", Scoring::Report.new(run), "", "Recent runs", Scoring::Report.history(ScoreRun.last(10))
  end

  desc "List earlier score runs, or show one in full with RUN=id. Free."
  task scores: :environment do
    if ENV["RUN"].present?
      run = ScoreRun.find(ENV["RUN"])
      puts Scoring::Report.new(run), "", "Instructions (version #{run.prompt_version})", "", run.instructions
    elsif ScoreRun.none?
      puts "No score runs yet."
    else
      puts Scoring::Report.history(ScoreRun.all)
    end
  end

  desc "Label the notes on past jobs that need it. Spends money, so it asks first. LIMIT=10 does only 10."
  task label: :environment do
    model = choose_model.call(Rails.configuration.x.claude.label_model)
    waiting = JobLabel.jobs_to_label
    jobs = ENV["LIMIT"].present? ? waiting.first(Integer(ENV["LIMIT"])) : waiting
    abort "Every job with notes is already labeled." if jobs.empty?

    ask_first.call("makes #{jobs.size} calls", model, Scoring::LabelEstimate.new(model).describe(jobs.size))

    done = 0
    cost = 0
    errors = []
    Labelling::LabelJobs.new(model:).call(jobs) do |job, reply|
      cost += reply.cost_usd.to_f
      reply.error ? errors << "#{job.reference}: #{reply.error}" : done += 1
      puts "#{done} of #{jobs.size}" if reply.error.nil? && (done % 50).zero?
    end

    puts "Labeled #{done} jobs for #{Scoring::Report.dollars(cost)}. #{waiting.size - done} still to do."
    puts "Failed calls:", errors if errors.any?
  end

  desc "Score Claude's labels on 135 past jobs. Spends money, so it asks first. MODEL=... tries another model."
  task score_labels: :environment do
    model = choose_model.call(Rails.configuration.x.claude.label_model)
    abort "The history isn't loaded. Run rake history:load first." unless Job.exists?(reference: "LF-0001")

    score = Scoring::RunLabelScore.new(model:)
    warn_about_notes.call(score.changed_jobs)
    ask_first.call("makes #{score.size} calls", model, Scoring::LabelEstimate.new(model).describe(score.size))

    run = score.call { |result| print(result["outcome"] == "right" ? "." : "X") }
    puts "", "", Scoring::LabelReport.new(run), "", "Recent runs", Scoring::LabelReport.history(LabelScoreRun.last(10))
  end

  desc "List earlier label score runs, or show one in full with RUN=id. Free."
  task label_scores: :environment do
    if ENV["RUN"].present?
      run = LabelScoreRun.find(ENV["RUN"])
      puts Scoring::LabelReport.new(run), "", "Instructions (version #{run.prompt_version})", "", run.instructions
    elsif LabelScoreRun.none?
      puts "No label score runs yet."
    else
      puts Scoring::LabelReport.history(LabelScoreRun.all)
    end
  end

  desc "Score Claude on 12 sample booking requests. Spends money, so it asks first. MODEL=... tries another model."
  task score_bookings: :environment do
    model = choose_model.call(Rails.configuration.x.claude.model)
    score = Scoring::RunBookingScore.new(model:)
    past = BookingScoreRun.where(model:).select(&:complete?).map(&:cost_usd)
    chats = Booking.joins(:messages).distinct.select { |booking| booking.chat_setup["model"] == model }
    estimate = if past.any?
                 "about #{Scoring::Report.dollars(past.sum / past.size)}, going by earlier runs"
               elsif chats.any?
                 each = chats.sum(&:chat_cost) / chats.sum { |booking| booking.messages.typed.count }
                 "about #{Scoring::Report.dollars(each * score.messages_count)}, going by earlier chats"
               else
                 "an unknown amount, as this model hasn't been used yet"
               end
    ask_first.call("sends #{score.messages_count} messages in #{score.size} chats", model, estimate)

    begin
      run = score.call { |result| puts Scoring::BookingReport.line(result) }
    rescue Scoring::RunBookingScore::NotReady => e
      abort e.message
    end

    puts "", Scoring::BookingReport.new(run), "", "Recent runs", Scoring::BookingReport.history(BookingScoreRun.last(10))
  end

  desc "List earlier booking score runs, or show one in full with RUN=id. Free."
  task booking_scores: :environment do
    if ENV["RUN"].present?
      run = BookingScoreRun.find(ENV["RUN"])
      puts Scoring::BookingReport.new(run), "", "Instructions (version #{run.prompt_version})", "", run.instructions
    elsif BookingScoreRun.none?
      puts "No booking score runs yet."
    else
      puts Scoring::BookingReport.history(BookingScoreRun.all)
    end
  end
end

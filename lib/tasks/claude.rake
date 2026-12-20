namespace :claude do
  desc "Score Claude on the marked jobs. Spends money, so it asks first. MODEL=... tries another model."
  task score: :environment do
    model = ENV["MODEL"].presence || Rails.configuration.x.claude.model
    prices = Rails.configuration.x.claude.prices
    abort "Unknown model: #{model}. Choose from #{prices.keys.join(', ')}." unless prices.key?(model)

    count = Scoring::RunScore.scenarios.size
    past = ScoreRun.where(model:).flat_map(&:results).pluck("cost_usd").compact + Review.where(model:).where.not(cost_usd: nil).pluck(:cost_usd)
    estimate = past.any? ? "about #{Scoring::Report.dollars(past.sum.to_f / past.size * count)}, going by earlier calls" : "an unknown amount, as this model hasn't been used yet"

    changed = Scoring::RunScore.changed_jobs
    puts "Notes were added or are missing on #{changed.to_sentence}, which could change the score." if changed.any?

    print "This makes #{count} calls to #{model} and costs #{estimate}. Continue? [y/N] "
    $stdout.flush
    abort "\nNothing was sent." unless $stdin.gets.to_s.strip.casecmp?("y")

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
end

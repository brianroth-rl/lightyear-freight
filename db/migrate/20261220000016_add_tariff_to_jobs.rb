class AddTariffToJobs < ActiveRecord::Migration[7.1]
  def change
    # Fixed when the job is booked. Blank on jobs booked before tariffs, and where there is none.
    change_table :jobs, bulk: true do |t|
      t.decimal :tariff_rate, precision: 5, scale: 2
      t.integer :tariff_amount
    end
  end
end

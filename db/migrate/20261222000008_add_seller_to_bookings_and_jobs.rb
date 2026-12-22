# Who the cargo comes from. Jobs from before there were sellers have none.
class AddSellerToBookingsAndJobs < ActiveRecord::Migration[7.1]
  def change
    add_reference :bookings, :seller, foreign_key: { to_table: :accounts }
    add_reference :jobs, :seller, foreign_key: { to_table: :accounts }
  end
end

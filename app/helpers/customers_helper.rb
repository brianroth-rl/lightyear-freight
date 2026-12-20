module CustomersHelper
  # A robot drawn by a public website. It only gets the customer's number, and draws the same robot every time.
  def customer_picture(customer)
    image_tag "https://robohash.dark-gaming.com/customer-#{customer.id}?size=240x240",
              alt: "Profile picture of #{customer.name}", width: 120, height: 120, referrerpolicy: "no-referrer",
              class: "size-30 shrink-0 rounded-box bg-base-300"
  end
end

module AccountsHelper
  # The company's logo if it has one. Otherwise a robot, drawn by a public website that only gets the account's number and
  # draws the same robot every time.
  def account_picture(account)
    classes = class_names("size-30 shrink-0 rounded-box", account.logo_url? ? "bg-slate-500 object-contain p-3" : "bg-base-300")
    image_tag account.logo_url.presence || "https://robohash.dark-gaming.com/customer-#{account.id}?size=240x240",
              alt: "#{account.logo_url? ? 'Logo' : 'Profile picture'} of #{account.name}", width: 120, height: 120,
              referrerpolicy: "no-referrer", class: classes
  end
end

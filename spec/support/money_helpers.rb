# How an amount looks in a page's HTML: the symbol, the number, then "credits" for screen readers.
module MoneyHelpers
  def money(number)
    %(</svg>#{number}<span class="sr-only"> credits</span></span>)
  end
end

RSpec.configure { |config| config.include MoneyHelpers, type: :request }

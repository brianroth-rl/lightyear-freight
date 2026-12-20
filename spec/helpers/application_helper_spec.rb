require "rails_helper"

RSpec.describe ApplicationHelper do
  def text(html) = Nokogiri::HTML.fragment(html).text

  it "shows money with the credit symbol, and says credits to screen readers", :aggregate_failures do
    expect(text(helper.credits(1_234))).to eq("1,234 credits")
    expect(text(helper.credits(-50))).to eq("-50 credits")
    expect(text(helper.credits(0))).to eq("0 credits")
    expect(helper.credits(1_234)).to include("<svg", 'aria-hidden="true"')
    expect(helper.credits(-50)).to match(%r{>-<svg.*</svg>50<})
  end

  it "uses the symbol inside saved text, and still escapes the rest", :aggregate_failures do
    html = helper.with_credit_symbols("<b>9 hours</b>, is 7 × 150 cr")

    expect(html).to start_with("&lt;b&gt;9 hours&lt;/b&gt;, is 7 × <span").and include("</svg>150<")
    expect(helper.with_credit_symbols("Flat fee")).to eq("Flat fee")
    expect(helper.with_credit_symbols(nil)).to eq("")
  end

  it "links only the right invoice number, and still escapes the rest", :aggregate_failures do
    html = helper.with_invoice_link("<i>INV-10</i> isn't INV-101.", "INV-10")

    expect(html).to eq('&lt;i&gt;<a class="link" href="/invoices/INV-10">INV-10</a>&lt;/i&gt; isn&#39;t INV-101.')
    expect(helper.with_invoice_link("No invoice.", nil)).to eq("No invoice.")
    expect(helper.with_invoice_link(nil, "INV-10")).to eq("")
  end
end

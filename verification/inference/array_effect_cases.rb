# frozen_string_literal: true

module ArrayEffectCases
  module_function

  def probes
    cases = {}
    [0, 1, 2].product(%w[a b], [false, true], [false, true]).each do |n, name, injected, inside|
      extra = injected ? ", &(#{name} << other if #{name}.length == 1; nil)" : ""
      edit = "a << ParcelTicket.new if a.length.==(#{n}#{extra})"
      loop_body = inside ? "a.each { |x| consume(x); #{edit} }" : "#{edit}; a.each { |x| consume(x) }"
      cases[:"probe_#{cases.size}"] = "a = [ParcelTicket.new]; b = a; #{loop_body}"
    end
    [
      "a.push((b << other; ParcelTicket.new)); a.pop",
      "a << ParcelTicket.new if (b << other; false)",
      "a << ParcelTicket.new if a.length.==(0, &(b << other; nil))",
      "a[0] = (b << other; ParcelTicket.new)",
      "b.push(other).pop(0)",
      "a << other; a.push(&nil); a.pop"
    ].each do |edit|
      cases[:"probe_#{cases.size}"] = "a = [ParcelTicket.new]; b = a; #{edit}; a.each { |x| consume(x) }"
    end
    cases
  end
end

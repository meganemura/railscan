require_relative "partial_receiver"
raise unless PartialReceiver.normal_type("::Row | ::Array[::Row]",:record_body)=="::Row"
raise if PartialReceiver.normal_type("::Row | ::Array[::Row]",:first)
raise if PartialReceiver.normal_type("::Row | ::Array[::Other]",:record_body)
raise unless PartialReceiver.direct("<%= nav(row, compact: true) %>","nav","row")
raise if PartialReceiver.direct("<%= nav(other) %>","nav","row")
raise if PartialReceiver.direct("<%= other.nav(row) %>","nav","row")
def source(text)
  PartialReceiver.render(text,"items/nav","row")
end
raise unless source('<%= render "items/nav", row: @row %>')
raise if source('<%= render "items/nav", row: @other %>')
raise if source('<%= render "items/nav", row: @row, **opts %>')
raise if source('<%= render other, row: @row %>')

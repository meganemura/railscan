# frozen_string_literal: true
require_relative "record_slice"
src = <<~'SRC'
  def self.first(x)
    write(user: x, note: "msg #{x}", severity: 2)
  end
  def self.second(y)
    write(user: y, note: "tag:" + y.to_s)
  end
SRC
def fields(source,closed:true)
  RecordSlice.analyze(source,"case.rb",:write,closed:)[:fields]
end
expected = {"note"=>["::String"],"severity"=>["::Integer","nil"]}
raise unless fields(src) == expected && fields(src,closed:false).empty?
raise unless fields(src+"write(**external)").empty?
raise unless fields(src+"write(note: 1, note: 2)").empty?
raise unless fields(src+"write(user: x)")["note"] == ["::String","nil"]
raise if fields(src+"write(note: external)")["note"]
raise unless fields(src+"write(note: external)")["severity"] == ["::Integer","nil"]
raise unless fields(src+"obj.write(note: 'x')").empty?

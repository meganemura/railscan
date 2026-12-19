# frozen_string_literal: true
require_relative "task_deliveries"
ENV["TASK_ENV_READ"] = "1"
src = <<~'SRC'
  token = ENV["UNSET"]
  Token.eligible.find_each do |row|
    Example.perform_later(row, token: token)
  end
SRC
def infer(source)
  parsed = Prism.parse(source)
  raise unless parsed.success?
  rows = []
  TaskDeliveries.walk(parsed.value,{},rows)
  origin = rows.first.dig(:origins,"token")
  TaskScalars.resolve(origin,[]) if origin
end
raise unless infer(src)[:domain] == "::String | nil"
['other["X"]','ENV.fetch("X")','ENV["X"] || 3','ENV["X"]; token = 3'].each do |expr|
  raise if infer(src.sub('ENV["UNSET"]',expr))
end
raise if infer(src.sub("|row|","|row; token|"))
raise if infer(src.sub("row, token:", "(token = row), token:"))
raise if infer(src.sub("Token.eligible","Token.eligible(token = 3)"))
if ARGV.any?
  report = JSON.parse(File.read(ARGV.first))
  state = report["state"].to_h
  raise unless state[["::NotifyJob","arg",2]] == "::String | nil"
  raise if state.key?(["::PairJob","arg",1])
  raise unless state[["::NotifyJob","ivar","@cursor"]] == state.fetch(["::NotifyJob","return","cursor_value"])
end

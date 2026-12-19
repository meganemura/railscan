require "active_support/all"
require "stringio"
require "logger"
custom=Object.new
def custom.error(*) = :custom
standard=ActiveSupport::Logger.new(StringIO.new)
raise unless standard.info("ok")==true
loggers=[[],[standard],[custom,standard],[standard,custom]]
values=loggers.map{|list|ActiveSupport::BroadcastLogger.new(*list).error("probe")}
raise unless values==[nil,true,:custom,true]
p values

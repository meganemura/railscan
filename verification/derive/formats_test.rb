# frozen_string_literal: true
require_relative "actions"
require "rbs"

out = ARGV.fetch(0)
Dir.mkdir(out)
src = "#{out}/probe.rb"
File.write(src, <<~SOURCE)
  class FormatProbeController < ActionController::Base
    def choose
      respond_to do |format|
        format.html { redirect_to "/local" }
        format.json { render plain: "ok" }
      end
    end
    def stop
      respond_to { |f| f.html { return head :ok }; f.json { "next" } }
      "after"
    end
    def write
      respond_to { |f| f.html { self.note = "raw" }; f.json { "ok" } }
    end
    def request_value
      respond_to { |f| f.html { self.note = params[:to] }; f.json { "ok" } }
    end
    def early
      return if @skip
      choose
    end
    def missing
      respond_to { |f| f.html { self.note = "set" if @flag }; f.json { "ok" } }
    end
    def duplicate
      respond_to { |f| f.html { "first" }; f.html { "later" } }
    end
    def registration
      respond_to { |f| f.json { "ok" }; return nil if @skip }
    end
  end
SOURCE
def check(src,out,lost,expect)
  Actions.replay(src,out,lost)
  rows = JSON.parse(File.read("#{out}/evidence.json")).fetch("rows")
  raise rows.inspect unless rows.map { _1["result"] } == expect
  RBS::Parser.parse_signature("class Probe\n#{File.read("#{out}/members.rbs")}\nend")
end

ENV.delete("SCALAR_PARAMS")
mixed = "::Integer | ::String"
normal = [mixed,"::String | true","::String",nil,"#{mixed} | nil","::String | nil",nil,"::String | nil"]
check(src,"#{out}/open",[],normal)
ENV["SCALAR_PARAMS"] = "1"
normal[3] = "::String | nil"
check(src,"#{out}/closed",[],normal)
check(src,"#{out}/lost",["respond_to"],[nil]*8)
check(src,"#{out}/wide",["scalarParam"],normal.each_with_index.map { |v,i| i == 3 ? nil : v })
check(src,"#{out}/no-writer",["writer"],normal.each_with_index.map { |v,i| [2,3,5].include?(i) ? nil : v })
check(src,"#{out}/no-guard",["registration"],normal.take(7)+[nil])

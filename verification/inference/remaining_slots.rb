# frozen_string_literal: true
require "digest"
counter,boot,dir,out = ARGV
require File.expand_path(counter)
facts = JSON.parse(File.read(boot))
slots = SigCount.slots(facts,dir).first
methods = SigCount.methods(dir)
remaining = slots.flat_map do |(owner,single,name),v|
  m = methods[[owner,single,name]]
  rows = v["params"].reject { |_,typed| typed }.keys.map do |param|
    [owner,single,name,param,m && m["params"][param] ? "bare" : "absent"]
  end
  unless v["result"]
    reason = if !m
      "absent"
    elsif name=="initialize" && m["result"].is_a?(RBS::Types::Bases::Void)
      "init"
    else
      "bare"
    end
    rows << [owner,single,name,"return",reason]
  end
  rows
end
summary = Derived.summary(slots)
raise unless summary["derived"]+remaining.size==summary["slots"]
p remaining.group_by { _1[3]=="return" ? "result" : "param" }.transform_values { _1.map(&:last).tally }
File.write(out,JSON.generate({boot:Digest::SHA256.file(boot).hexdigest,counter:Digest::SHA256.file(counter).hexdigest,summary:,remaining:}))

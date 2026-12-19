require "json"
require "digest"
out,*paths=ARGV
raise unless paths.size==12
groups=paths.each_slice(2).map do |pair|
  docs=pair.map{|path|JSON.parse(File.read(path))}
  docs.each do |doc|
    %w[missing added held drift errors_removed].each{|k|raise k unless doc.fetch(k).empty?}
  end
  raise unless docs.first.fetch("gains").tally==docs.last.fetch("gains").tally
  docs
end
groups.each_with_index do |docs,i|
  docs.each do |doc|
    errors=doc.fetch("errors_added")
    raise unless errors.sum(&:last)==(i==3 ? 2 : 0)
    errors.each do |(_,diag),_|
      raise unless diag["code"]=="Ruby::NoMethod" && diag.fetch("message").include?("to_i")
    end
  end
end
limit,one,both,units,full,withdraw=groups.map{|pair|pair.first["gains"]}
raise unless limit==one && limit.map(&:last)==["limit"]*3
raise unless both-limit==(both.select{|x|x.last=="distinct"}) && both.size==4 && (limit-both).empty?
raise unless units.size==31 && (units-full).empty? && (full-units).map(&:last)==["to_i"]*2
raise unless (withdraw-full).empty? && (full-withdraw).map(&:last).tally=={"minute"=>8}
raise unless (both & full).empty?
File.write(out,JSON.generate({relation:both,duration:full,withdraw_minute:full-withdraw,
  dependencies:["standard numeric Duration value.to_i returns Integer","stable Rails lookup and alias bodies"],
  inputs:paths.map{|path|Digest::SHA256.file(path).hexdigest},verified:false,rename:false}))
puts [both.size,full.size,withdraw.size].inspect

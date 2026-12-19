require "json"
dir,path=ARGV
old = File.readlines("#{dir}/same").map(&:to_i)
sends = JSON.parse(File.readlines("#{dir}/send.log")[-2])
safe = JSON.parse(File.readlines("#{dir}/clean.log").last)
rows = File.readlines(path).map { |s| s.chomp.split("\t") }.to_h { |line,kind,*| [Integer(line),kind] }
raise unless rows.size == 359 && old.size == 22 && sends.size == 76 && (safe - sends).empty?
raise unless (sends | old).size == 92 && ((sends | old) - rows.keys).empty?
status = rows.to_h do |line,kind|
  category = if safe.include?(line) then "terminal_checked"
    elsif old.include?(line) then "prior"
    elsif sends.include?(line) then "NoRet_pending"
    elsif kind == "direct" then "dispatch_or_type_pending"
    else kind
    end
  [line,category]
end
raise unless safe.sort == sends.sort
File.write("#{dir}/classified.tsv",status.map { |k,v| "#{k}\t#{v}\n" }.join)
puts JSON.generate(status.values.tally)

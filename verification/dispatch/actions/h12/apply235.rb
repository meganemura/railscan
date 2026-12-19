require "json"
root=ARGV.fetch(0)
ARGV[1]="verify230"
load File.join(__dir__,"tail234.rb")
proof=JSON.parse(File.read("#{root}/tail234.json"))
%w[fetch_email_blocklist_job fetch_iana_tlds_job restic_job].each do |file|
  body=File.read("tmp/pre235-#{file}.rbs")
  eligible=proof["eligible"].select{|key|proof["proven"].fetch(key)["path"]=="app/jobs/#{file}.rb" && key.end_with?("#perform")}
  unless eligible.empty?
    abort unless eligible.one? && body.include?("class #{eligible.first.split("#").first} ")
    pattern=/^  def perform: \((?:\*untyped args)?\) \?\{ \(\?\) -> untyped \} -> untyped$/
    abort unless body.scan(pattern).one?
    body.sub!(pattern){|s| s.sub(/untyped$/,proof["proven"].fetch(eligible.first).fetch("type"))}
  end
  File.write("#{root}/sig/sigfactory/#{file}.rbs",body)
end

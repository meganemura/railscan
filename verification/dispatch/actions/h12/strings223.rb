load File.join(__dir__,"dom222.rb")
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
body=File.read("tmp/pre223.rbs")
groups={"as_whitespace"=>%w[squish squish! strip_heredoc],"as_inflections"=>%w[demodulize humanize pluralize singularize titleize underscore],"as_truncate"=>%w[truncate truncate_words truncate_bytes],"as_remove"=>%w[remove remove!]}
groups.each do |dep,names|
  next if held.include?(dep)
  names.each do |name|
    raise name unless body.sub!(/^(  def #{Regexp.escape(name)}: .* -> )untyped$/,'\1::String')
  end
end
File.write("#{root}/sig/sigfactory/string.rbs",body)
File.write("#{root}/strings223-proof.json",JSON.pretty_generate({groups:,held:}))

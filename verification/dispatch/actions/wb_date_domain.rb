require "digest"
require "rbs"
require "json"
require "fileutils"
base,out,flow=ARGV
raise if File.exist?(out)
src=File.read(base+"/embed_provider.rbs")
raise unless Digest::SHA256.hexdigest(src)=="513623d8fb8082995ca3d8b4cde2221469efe297194c608e62a7d864095910b3"
raise unless Digest::SHA256.file(flow).hexdigest=="8f156c80e4a34d52194fb56058d04d949aa237b4726a1efcbe39342b151b6dae"
proof=JSON.parse(File.read(flow))
raise unless proof.dig("deps","app/models/embed_provider.rb")=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-%w[dates conversion]).empty?
doc=proof.fetch("doc").fetch(0)
raise unless File.readlines(base+"/oauth/client_metadata_document.rbs").include?(doc)
alias_decl=doc.gsub("document_value","decoded_setting").sub(" = "," = ::Date | ::Time | ::ActiveSupport::TimeWithZone | ")
raise unless src.sub!("(::document_value prefix)",hold.include?("dates") ? "(untyped prefix)" : "(::decoded_setting prefix)")
unless hold.include?("dates")
  src=alias_decl+src
  unless hold.include?("conversion")
    %w[entries entry].each{|arg|raise unless src.sub!("(untyped #{arg})","(::decoded_setting #{arg})")}
  end
end
RBS::Parser.parse_signature(src)
if ENV["SPARSE"]=="1"
  FileUtils.mkdir_p(out)
else
  FileUtils.cp_r(base,out)
end
File.write(out+"/embed_provider.rbs",src)
File.write(out+".json",JSON.pretty_generate({source:proof.fetch("deps"),boot:proof.fetch("boot"),held:hold,
  requires:"fresh standard JSON, dates or zoned times, ordinary lookup and closed private edges, no mutation; time decomposition yields only decoded scalars",
  verified:false,rename:false}))

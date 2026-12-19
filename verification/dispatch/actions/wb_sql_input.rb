require "rbs"
require "json"
require "digest"
require "fileutils"
base,out = ARGV
raise if File.exist?(out)
proof = JSON.parse(File.read(base+".json"))
raise unless proof["boot"]=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
src = File.read(base+"/arel.rbs")
line = src.lines.grep(/^  def self.sql: /)
raise unless line.one? && line.first.end_with?(" -> untyped\n")
proof["sql_input"] = {signature:Digest::SHA256.hexdigest(src),assumes:"one ordinary string, no binds, returns SqlLiteral subclass of String; not a contract for SQL result"}
src.sub!(line.first,"  def self.sql: (::String sql_string) -> ::String\n              | "+line.first.delete_prefix("  def self.sql: "))
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/arel.rbs",src)
File.write(out+".json",JSON.pretty_generate(proof))

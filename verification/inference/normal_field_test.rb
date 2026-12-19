# frozen_string_literal: true
require_relative "normal_field"
require_relative "normal_fixture"

src = <<~CODE
  class Box
    def load
      x = if first
        data.to_s
      elsif second
        bounced!
      end
      @saved = clean(convert(x))
      if @saved.empty? || @saved.nil?
        nil
      end
    end
    def convert(x)
      return x if x.encoding == Encoding::UTF_8
      x.b.encode(Encoding::UTF_8, invalid: :replace)
    end
    def clean(x) = x.strip
    def read = @saved
  end
CODE
[[src,:load],*ARGV.map { |f| [File.read(f),:required_info] }].each do |text,entry|
  _,sites = fixture(text,entry)
  api = standard_api
  digest = Digest::SHA256.hexdigest(text)
  proof = NormalField.solve(text,entry,sites,api,digest:,closed:true)
  raise unless proof[:field] == "::String | nil" && proof[:normal] == "::String"
  raise unless proof[:reads].any? && proof[:reads].values.count("::String") == 1 && proof[:reads].value?(proof[:field])
  raise if NormalField.solve(text,entry,sites,api,digest:,closed:false)
  raise if NormalField.solve(text,entry,sites,api.except(["nil",:encoding,0]),digest:,closed:true)
  other = text.sub(/end\s*\z/,"def mutate; #{proof[:name]} ||= 9; end; end")
  raise if NormalField.solve(other,entry,sites,api,digest:,closed:true)
  _,new_sites = fixture(other,entry)
  updated = NormalField.solve(other,entry,new_sites,api,digest:Digest::SHA256.hexdigest(other),closed:true)
  raise unless updated[:normal] == "::String" && !updated[:field] && updated[:reads].values.compact == ["::String"]
  p proof.slice(:name,:argument,:normal,:field,:reads,:verified)
end
interrupted = src.sub("if @saved", "other; if @saved")
_,sites = fixture(interrupted,:load)
r = NormalField.solve(interrupted,:load,sites,standard_api,digest:Digest::SHA256.hexdigest(interrupted),closed:true)
raise unless r[:reads].values.uniq == ["::String | nil"]

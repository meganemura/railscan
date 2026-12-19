require_relative "normalization_image"
require_relative "document_boundary_test"

Time.zone = "UTC"
coder = ActiveRecord::Coders::JSON.new
raw = '[null, false, 0, "s", [], ["s","t"], {"k":null}, "2024-01-01", "2024-01-01T00:00:00Z"]'
[false,true].each do |setting|
  ActiveSupport.parse_json_times = setting
  values = coder.load(raw)
  lengths = values.map do |v|
    items = Array(v)
    labels = items.map { |x| x.to_s.strip.downcase }.select { |x| !x.empty? }
    tags = v.nil? ? nil : Array(v).map(&:to_s)
    raise unless labels.all?(String) && (!tags || tags.all?(String))
    raise unless labels.empty? || (v.to_s.presence || labels.first).is_a?(String)
    items.size
  end
  raise unless lengths.last==(setting ? 10 : 1)
  p [setting,lengths]
end
raise if NormalizationImage.evidence(nil,nil,normal_string:false,ordinary_array:true)
raise if NormalizationImage.evidence(nil,nil,normal_string:true,ordinary_array:false)

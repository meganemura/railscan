# The frozen boot does not record this value. Only a counterfactual is allowed here.
module DecoderBoundary
  def self.check!
    case ENV["DECODER_TRIAL"]
    when "assume_fresh_standard_with_dates"
      warn "conditional: standard decoder including Date, TimeWithZone and ordinary conversion images"
      return true
    when "assume_fresh_standard_no_dates"
      warn "conditional only: fresh closed JSON, standard conversions, parse_json_times false/nil"
      return false
    else
      abort "DB decoding not closed: withhold both input slots and their local rules"
    end
  end
end

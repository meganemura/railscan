require_relative "view_contract_probe"
include ViewContractProbe

source = "def button_to: (?untyped name, ?untyped options, ?untyped html_options) ?{ (untyped) -> untyped } -> untyped"
raise unless transfer(NAV,source,custom:false,forward:true).include?("**untyped options")
raise if transfer(NAV,source,custom:false,forward:false).include?("**untyped options")
raise if transfer("::Other",source,custom:false,forward:true)
raise if transfer(NAV,source.delete_suffix("untyped")+"::Integer",custom:false,forward:true)
custom = "def house_md: (?untyped content, ?escape: untyped, **untyped options) ?{ (?) -> untyped } -> untyped"
raise if transfer(TAG+"::TagBuilder",custom,custom:false,forward:true)
raise unless transfer(TAG+"::TagBuilder",custom,custom:true,forward:true).end_with?(" -> ::String")
raise if transfer(TAG+"::TagBuilder",custom.sub("house_md","some_extension"),custom:true,forward:true)
require_relative "view_probe_audit"
one = ["path",{"code"=>"Ruby::BlockTypeMismatch","message"=>"type T(1)","start"=>{"line"=>1}}]
two = ["path",one.last.merge("message"=>"type T(2)")]
d = ViewProbeAudit.difference({one=>1},{two=>1})
raise unless d[:raw].size==2 && d[:number_only].size==1
raise unless ViewProbeAudit.difference({one=>1},{two=>2})[:number_only].empty?
raise unless ViewProbeAudit.difference({one=>1},{["other",two.last]=>1})[:number_only].empty?

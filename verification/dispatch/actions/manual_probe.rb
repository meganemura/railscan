record = Struct.new(:id).new
rollback = Class.new(StandardError)
begin
  raise rollback
rescue rollback
  nil
end
raise unless record.tap { |r| raise unless r.id.nil? }.equal?(record)
values = []
"prefix-123".gsub(/prefix-(\d+)/) { values << $1; "" }
"prefix-".gsub(/prefix-(\d+)?/) { values << $1; "" }
"prefix-123".gsub(/prefix-(\d+)/) { /x/.match("x"); values << $1; "" }
raise unless values == ["123", nil, nil]

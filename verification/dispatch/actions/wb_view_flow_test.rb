base,full,none,entry_held,mode_held=ARGV
def rows(dir)
  %w[books_helper user].map do |file|
    File.readlines(dir+"/"+file+".rbs").grep(/def (can_edit|editor_of)\?:/).fetch(0)
  end
end
raise unless rows(base)==rows(none)
raise unless rows(full).all? { _1.include?("::Book book") && _1.end_with?(" -> bool\n") }
raise unless rows(entry_held).all? { _1.include?("untyped book") && _1.end_with?(" -> bool\n") }
raise unless rows(mode_held).first.end_with?(" -> untyped\n") && rows(mode_held).last==rows(full).last
# Reader may become nil even after the first predicate succeeds.
actor=Struct.new(:answer) { def check = answer }
[true,false].repeated_permutation(2) do |first,second|
  [nil,actor.new(true),actor.new(false),actor.new(:unexpected)].each do |reader|
    begin
      result=first && !second && reader.check
      raise if first && !second && !reader
      raise unless [true,false].include?(result) == !(first && !second && reader.answer==:unexpected)
    rescue NoMethodError => e
      raise unless first && !second && reader.nil? && e.name==:check
    end
  end
end

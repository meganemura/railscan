module ArrayReader
  module_function
  def reached?(positions,path,node,decl)
    loc = node.location
    hits = positions.select do |(file,start,_,name),*|
      file == path && name == node.name.to_s &&
        start.values_at("line","column") == [loc.start_line,loc.start_character_column]
    end
    hits.one? && hits.first[1..2] == ["typed",[decl]]
  end
end

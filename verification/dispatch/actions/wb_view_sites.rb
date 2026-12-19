require "prism"
require "digest"

# Inventory only. Split ERB statements cannot be treated as unreachable.
module ViewSites
  module_function
  def scan(root,names)
    implicit=Hash.new { |h,n| h[n]=[] }
    explicit=[]
    unknown=[]
    Dir.glob(root+"/app/{helpers,views}/**/*").sort.each do |path|
      next unless File.file?(path) && path.match?(/\.(rb|erb|jbuilder)$/)
      source=File.read(path)
      next unless names.any? { source.include?(_1) }
      file=path.delete_prefix(root+"/")
      sha=Digest::SHA256.hexdigest(source)
      fragments=if path.end_with?(".erb")
        source.to_enum(:scan,/<%[=-]?(.*?)-?%>/m).map do
          match=Regexp.last_match
          [match[1],match.pre_match.count("\n")+1,source[0...match.begin(1)].bytesize]
        end
      else
        [[source,1,0]]
      end
      fragments.each do |code,line,offset|
        hits=names.select { code.match?(/\b#{Regexp.escape(_1)}\b/) }
        next if hits.empty?
        tree=Prism.parse(code)
        unless tree.success?
          unknown << [file,line,sha,hits]
          next
        end
        tree.value.breadth_first_search do |node|
          if Prism::CallNode===node && hits.include?(node.name.to_s)
            name=node.name.to_s
            loc=node.message_loc
            site=[file,line+loc.start_line-1,offset+loc.start_offset,sha]
            if node.receiver
              explicit << [name,site]
            else
              implicit[name] << site
            end
          end
          false
        end
      end
    end
    [implicit,explicit,unknown]
  end
end

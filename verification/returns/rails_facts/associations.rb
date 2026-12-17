# frozen_string_literal: true

module RailsFacts
  class Associations
    KINDS = %i[has_many belongs_to has_one has_and_belongs_to_many].freeze

    def initialize(db,boot)
      @db, @boot = db, boot
    end

    def resolve(owner, name, stack = [])
      edge = [owner,name]
      return if stack.include?(edge)
      meta = @db.models[owner] or return
      matches = meta[:macros].select { |_,call,key,_| key == name && KINDS.include?(call.name) }
      return unless matches.one?
      site,call,_,opts = matches.first
      trace = [site.merge(owner:,name:)]
      observed = @boot.dig(owner,"associations",name)
      return if @boot.any? && !observed
      return if opts["polymorphic"]
      if opts["through"]
        middle, via = resolve(owner,opts["through"],stack+[edge])
        return unless middle
        trace.concat(via)
        candidates = opts.key?("source") ? [opts["source"]] : [name,@db.singular(name)].uniq
        if opts["source_type"]
          refs = @db.models[middle][:macros].select { |_,_,n,o| candidates.include?(n) && o["polymorphic"] }
          return unless refs.one?
          trace << refs.first.first.merge(owner: middle,name: refs.first[2])
          target = opts["source_type"]
        else
          paths = candidates.filter_map { resolve(middle,_1,stack+[edge]) }
          return unless paths.one?
          target, sources = paths.first
          trace.concat(sources)
        end
      else
        many = %i[has_many has_and_belongs_to_many].include?(call.name)
        target = opts.fetch("class_name", (many ? @db.singular(name) : name).camelize).to_s.delete_prefix("::")
        nested = "#{owner.deconstantize}::#{target}"
        target = nested if @db.models.key?(nested)
        target = observed if observed
      end
      return if observed && observed != target
      [target, trace] if @db.models.key?(target)
    end
  end
end

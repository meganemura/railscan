require_relative "row_pair"
example = <<~SRC
  def bounds(index:, items:)
    remaining = rows.excluding(items)
    if index < 1
      right = rows.minimum(:score) || 2
      left = right - 1
    else
      left, right = remaining.offset(index - 1).limit(2).pluck(:score)
      left ||= rows.maximum(:score)
      right ||= left + items.count.succ
    end
    [left, right]
  end
SRC
def infer(src,cols=["score"])
  tree = Prism.parse(src)
  raise unless tree.success?
  math = RowPair.new(cols,{},[:rows])
  [math.infer(tree.value.statements.body.first,{index: :int,items: :array}),math.exceptions]
end
normal,errors = infer(example)
raise unless normal.sort==[[:float,:float],[:int,:int]] && errors==[[1,0,:nil]]
raise unless infer(example,[]).first.nil?
raise unless infer(example.sub("right ||= left + items.count.succ","right ||= input")).first.nil?
raise unless infer(example.sub("right ||= left + items.count.succ","right ||= 0")).first.include?([:nil,:int])
raise unless infer(example.sub("rows.minimum","rows.group(:id).minimum")).first.nil?

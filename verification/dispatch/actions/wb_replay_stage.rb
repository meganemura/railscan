module ReplayStage
  # One cumulative RBS image per prefix, from the original through reflection.
  FLAGS=%w[PAIR FRESH_ROLE CLOSED_ROWS PAIRED_NIL MERGE_INPUTS UPDATE_RETURNS ABSENT_KEY BUILDER_KEYS REFLECT_KEY FTS_TEXT ENUM_EXIT ENUM_FAMILY WRITERS DELEGATED_READERS].freeze
  IMAGES=%w[
    ab5be2144c85f904ea177c14a6e36890d0698129657c903665823df564763eb2
    9ef874b7dc15eddb3a4c1cfab693bbd6867b54255638e18886836d873d254f32
    b611b397026547915b22a2675611b81a46bd8313e6be10bbcc32ebf62e441899
    2034f6ea96dbede1c787ec068bded941ba1254ca0ffe8193ca3488183c886957
    08a3f383c2e7a89d1cb8e73d40e4a1b67c9490421eec330bc00f1dd833f05b0c
    88367fe1b3b2058e655c5a084cf214dd7d85317a4df7f4db5f52f5ed0fedac4c
    60e6b5c4fbdfdb44c93d13b246055e02b3600cc2bb0cfff7a20c96051ec5fb5a
    b3d1c88eb432dfeff3438f5b9c06c4e3d04f0521e6f9d6d05a8ac25e73305849
    0b9755ae75f92e252fb8a3c5b4043a44d78185d426b64b17293ccff06fc6f91e
    29ad2340d78c2f6ccb48ccbc849c6a461aa342d9b34d2299f65338b744f94a67
    f2d9b671e4f1f14f057ff6c0b0b5829810a60ceeec8b8e2fdc4de28f3bb6fa6f
    bc1896e1e2d5fedd2ab5a23aff87adb7483170400624a0e49b1b6ff930cf8739
    d69309cf1eb5d50478034353861b3fbbba0d74d1b210d703f31d0635625459bb
    1ca10b9c0a97a192dd09d2308f7f28ebfd5c10ec67b004d6400dde6c47294723
    f7e47b9b03f2321a7a1200e6cc98077b4e33d89da3a3b45918900bb7370252d6
    feadba67d907dccf426b1fdf35558d7ac28561a7acdcd256f353f277b4ff5d88
  ].freeze
  def self.validate!(dates,env,digest)
    active=FLAGS.select{|k| env[k]=="1"}
    raise "missing predecessor" unless active==FLAGS.take(active.size)
    raise "date decoder required" if !dates && !active.empty?
    raise "reflection required" if env["DISPATCH_BOUND"] && !active.include?("REFLECT_KEY")
    raise "pair required" if env["SHAPE"]=="1" && active.empty?
    if env["RECORD_EDGE"]=="1"
      raise unless dates && active.last=="WRITERS" && %w[WRITER_TAIL SENTINEL_EXIT INCLUDE_ARGUMENT].all?{|key|env[key]=="1"} && env["HOST_EDGE"]!="1" && digest=="c33a7920589bedf759e673b708ba5f3a31e76bd0fb26a5e55f7c8fb179c6d633"
      return
    end
    if env["HOST_EDGE"]=="1"
      raise unless dates && active.last=="WRITERS" && %w[WRITER_TAIL SENTINEL_EXIT INCLUDE_ARGUMENT].all?{|key|env[key]=="1"} && digest=="f456cf710632a325571e5cb2fea89a3409a15596915e203560a2f07c151d399a"
      return
    end
    if env["INCLUDE_ARGUMENT"]=="1"
      raise unless dates && active.last=="WRITERS" && env["WRITER_TAIL"]=="1" && env["SENTINEL_EXIT"]=="1" && digest=="028f04c7cfeac00ff13cf76e3d84e00a894f856d3f5fde5dd39e099796079b4b"
      return
    end
    if env["SENTINEL_EXIT"]=="1"
      raise unless dates && active.last=="WRITERS" && env["WRITER_TAIL"]=="1" && digest=="bbc825bf31236b19bba23b9842fc619701161fc7014b3f60be92ffdc43c369ae"
      return
    end
    if env["WRITER_TAIL"]=="1"
      raise unless dates && active.last=="WRITERS" && digest=="bd2ef1b46ade9209fc523c5db24e2dd8ccbe9c85f7d6209044c22e1251b92c82"
      return
    end
    raise "image mismatch" unless digest==IMAGES.fetch(dates ? active.size+1 : 0)
  end
end

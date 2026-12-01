require "./spec_helper"

describe SPIRVCross do
  it "reports the C API version it was built from" do
    SPIRVCross.api_version.should eq({0_u32, 68_u32, 0_u32})
  end

  it "encodes MSL versions" do
    SPIRVCross.msl_version(2, 1).should eq(20100)
    SPIRVCross.msl_version(3, 0, 1).should eq(30001)
  end

  it "checks the module header before parsing" do
    context = SPIRVCross::Context.new
    expect_raises(SPIRVCross::Error, /whole number of words/) { context.compiler(Bytes.new(21), :glsl) }
    expect_raises(SPIRVCross::Error, /magic/) { context.compiler(Bytes.new(20), :glsl) }
  end

  it "reports SPIRV-Cross parse errors" do
    bytes = Fixture.fragment.bytes.dup
    bytes[20, 4].fill(0xff_u8) # the first instruction now claims 65535 words
    expect_raises(SPIRVCross::Error, /could not parse SPIR-V/) { SPIRVCross::Context.new.compiler(bytes, :glsl) }
  end
end

describe SPIRVCross::Compiler do
  it "translates to GLSL 330 with the module's names" do
    compiler = SPIRVCross::Context.new.compiler(Fixture.fragment.bytes, :glsl)
    compiler.set(:glsl_version, 330).set(:glsl_es, false).set(:glsl_enable420pack_extension, false)
    source = compiler.compile
    source.should start_with("#version 330")
    source.should contain("uniform Params")
    source.should contain("color = params.tint;")
    source.should_not contain("binding")
  end

  it "translates to ESSL 300 with high default precision" do
    compiler = SPIRVCross::Context.new.compiler(Fixture.fragment.bytes, :glsl)
    compiler.set(:glsl_version, 300).set(:glsl_es, true).set(:glsl_es_default_float_precision_highp, true)
    source = compiler.compile
    source.should start_with("#version 300 es")
    source.should contain("precision highp float;")
  end

  it "translates to MSL with SPIR-V bindings as Metal indices" do
    compiler = SPIRVCross::Context.new.compiler(Fixture.fragment("shade").bytes, :msl)
    compiler.set(:msl_version, SPIRVCross.msl_version(2, 1)).set(:msl_platform, SPIRVCross::MSLPlatform::MacOS)
    compiler.set(:msl_enable_decoration_binding, true)
    source = compiler.compile
    source.should contain("fragment shade_out shade(")
    # MSL declares only the resources an entry point uses: the image is unused.
    source.should contain("constant Params& params [[buffer(2)]]")
    source.should_not contain("texture2d")
  end

  it "rejects options for another backend" do
    compiler = SPIRVCross::Context.new.compiler(Fixture.fragment.bytes, :glsl)
    expect_raises(ArgumentError, /applies to MSL, not GLSL/) { compiler.set(:msl_version, 20100) }
  end

  it "lists entry points and their names in translated source" do
    compiler = SPIRVCross::Context.new.compiler(Fixture.fragment("main").bytes, :msl)
    entry = compiler.entry_points.first
    entry.should eq(SPIRVCross::EntryPoint.new("main", :fragment))
    compiler.execution_model.should eq(SPIRVCross::ExecutionModel::Fragment)
    compiler.cleansed_name(entry).should eq("main")
    # MSL reserves `main`; the rename happens during translation.
    compiler.compile.should contain("fragment main0_out main0(")
    compiler.cleansed_name(entry).should eq("main0")
  end

  it "reflects resources, decorations and struct sizes" do
    fixture = Fixture.fragment
    compiler = SPIRVCross::Context.new.compiler(fixture.bytes, :glsl)
    ubo = compiler.resources(:uniform_buffer).first
    # Uniform buffers are listed by block type; the variable keeps its own name.
    ubo.name.should eq("Params")
    compiler.name(ubo.id).should eq("params")
    compiler.decoration(ubo.id, :binding).should eq(2)
    compiler.decoration(ubo.id, :location).should be_nil
    compiler.struct_size(ubo.base_type_id).should eq(144)
    compiler.member_name(ubo.base_type_id, 3).should eq("colors")
    compiler.member_decoration(ubo.base_type_id, 2, :offset).should eq(32)
    compiler.resources(:sampled_image).map(&.name).should eq(["image"])
    compiler.resources(:stage_input).map { |input| compiler.decoration(input.id, :location) }.should eq([2])
  end

  it "applies renames and decorations to the next compile" do
    fixture = Fixture.fragment
    compiler = SPIRVCross::Context.new.compiler(fixture.bytes, :glsl)
    compiler.set(:glsl_version, 330).set(:glsl_es, false).set(:glsl_enable420pack_extension, false)
    output = compiler.resources(:stage_output).first
    compiler.rename(output.id, "garnet_target0")
    compiler.name(output.id).should eq("garnet_target0")
    compiler.compile.should contain("out vec4 garnet_target0;")
    expect_raises(ArgumentError) { compiler.rename(output.id, "bad\0name") }
  end

  it "refuses use after its context closes" do
    context = SPIRVCross::Context.new
    compiler = context.compiler(Fixture.fragment.bytes, :glsl)
    context.close
    context.closed?.should be_true
    expect_raises(SPIRVCross::Error, /closed/) { compiler.compile }
    expect_raises(SPIRVCross::Error, /closed/) { context.compiler(Fixture.fragment.bytes, :glsl) }
    context.close
  end
end

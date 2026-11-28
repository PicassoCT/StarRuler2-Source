void presetFixture(const string& path, const string& name, int revision, const PaintLayout& layout) {
	JSONTree tree;
	JSONNode@ root=tree.root.makeObject();
	root["name"]=name; root["revision"]=revision; root["formation"]=layout.encode();
	tree.writeFile(path);
}

void test_preset_names_and_safe_stems() {
	require(!validPaintPresetName(""),"empty name");
	string longName; longName.resize(97);
	require(!validPaintPresetName(longName),"byte cap");
	require(!validPaintPresetName("line\nbreak"),"control characters");
	string del="x"; del[0]=127;
	require(!validPaintPresetName(del),"DEL rejected");
	require(validPaintPresetName("../Fleet: α/β"),"punctuation and UTF8 remain allowed");
	require(presetStem("../A")=="/fixture/formations/p2e2e2f41","no path traversal");
	require(presetStem("A")!=presetStem("a"),"case-insensitive filesystem collision avoided");
	require(presetStem("α")=="/fixture/formations/pceb1","UTF8 bytes preserved in stem");
}

void test_preset_alternating_revisions_and_recovery() {
	PaintLayout layout; layout.typeFor("escort",true); layout.cells[0]=1;
	require(savePaintPreset("Escort",layout),"first save");
	PaintPreset@ first=loadPaintPreset("Escort");
	require(first !is null && first.revision==1,"first revision");
	layout.cells[1]=1;
	require(savePaintPreset("Escort",layout),"second save");
	PaintPreset@ second=loadPaintPreset("Escort");
	require(second !is null && second.revision==2 && second.layout.cells[1]==1,"latest revision selected");
	fixtureWrite(presetStem("Escort")+".0.fp","{interrupted");
	PaintPreset@ recovered=loadPaintPreset("Escort");
	require(recovered !is null && recovered.revision==1 && recovered.layout.cells[1]==0,"broken newest copy recovers previous layout");
}

void test_preset_failed_write_preserves_previous_copy() {
	PaintLayout layout; layout.typeFor("escort",true);
	require(savePaintPreset("Escort",layout),"initial save");
	fixtureBlockWrites(true); layout.cells[0]=1;
	require(!savePaintPreset("Escort",layout),"failed write reported");
	PaintPreset@ old=loadPaintPreset("Escort");
	require(old !is null && old.revision==1 && old.layout.cells[0]==0,"old valid preset retained");
}

void test_preset_listing_only_loadable_names() {
	PaintLayout layout;
	require(savePaintPreset("Alpha",layout),"canonical save");
	require(savePaintPreset("Alpha",layout),"second canonical copy");
	presetFixture("/fixture/formations/renamed.fp","Stray",3,layout);
	presetFixture(presetStem("Wrong")+".0.fp","Different",2,layout);
	fixtureWrite("/fixture/formations/broken.fp","broken");
	array<string>@ names=listPaintPresets();
	require(names.length==1 && names[0]=="Alpha","only canonical loadable names, deduplicated");
	require(loadPaintPreset("Wrong") is null,"embedded name mismatch rejected");
}

void test_preset_revision_overflow_is_safe() {
	PaintLayout layout;
	presetFixture(presetStem("Full")+".1.fp","Full",2147483647,layout);
	require(!savePaintPreset("Full",layout),"overflow save rejected");
	PaintPreset@ old=loadPaintPreset("Full");
	require(old !is null && old.revision==2147483647,"latest valid revision remains intact");
}

import formation_paint;

const string digits = "0123456789abcdef";

bool validPaintPresetName(const string& name) {
	if(name.length == 0 || name.length > 96) return false;
	for(uint i=0; i<name.length; ++i)
		if(name[i] < 32 || name[i] == 127) return false;
	return true;
}

// Encode display names so a pilot can use punctuation or any script without
// turning the name into a path or colliding on a case-insensitive filesystem.
string presetStem(const string& name) {
	if(!validPaintPresetName(name)) return "";
	string stem = "p";
	for(uint i=0; i<name.length; ++i) {
		uint b = name[i];
		stem += digits.substr(b/16,1) + digits.substr(b%16,1);
	}
	return path_join(modProfile["formations"], stem);
}

class PaintPreset {
	string name;
	int revision;
	PaintLayout layout;
};

PaintPreset@ readPresetFile(const string& path) {
	if(!fileExists(path)) return null;
	JSONTree tree;
	tree.readFile(path);
	JSONNode@ root = tree.root;
	if(!root.isObject()) return null;
	auto@ title = root.findMember("name");
	auto@ revision = root.findMember("revision");
	auto@ data = root.findMember("formation");
	if(title is null || !title.isString() || revision is null || !revision.isInt()
		|| data is null || !data.isString()) return null;
	PaintPreset preset;
	preset.name = title.getString();
	preset.revision = revision.getInt();
	if(!validPaintPresetName(preset.name) || preset.revision <= 0
		|| !preset.layout.decode(data.getString())) return null;
	return preset;
}

PaintPreset@ loadPaintPreset(const string& name) {
	string stem = presetStem(name);
	if(stem.length == 0) return null;
	PaintPreset@ a = readPresetFile(stem+".0.fp");
	PaintPreset@ b = readPresetFile(stem+".1.fp");
	if(a !is null && a.name != name) @a = null;
	if(b !is null && b.name != name) @b = null;
	if(a is null || (b !is null && b.revision > a.revision)) return b;
	return a;
}

bool savePaintPreset(const string& name, const PaintLayout& layout) {
	string stem = presetStem(name);
	if(stem.length == 0) return false;
	PaintPreset@ old = loadPaintPreset(name);
	// Do not wrap the revision and overwrite the last recoverable copy.
	if(old !is null && old.revision == 2147483647) return false;
	int revision = old is null ? 1 : old.revision+1;
	// Alternate copies so interrupted writes leave the previous revision usable.
	string path = stem+"."+(revision%2)+".fp";
	JSONTree tree;
	JSONNode@ root = tree.root.makeObject();
	root["name"] = name;
	root["revision"] = revision;
	string data = layout.encode();
	root["formation"] = data;
	tree.writeFile(path);
	PaintPreset@ verify = readPresetFile(path);
	return verify !is null && verify.revision == revision && verify.name == name && verify.layout.encode() == data;
}

array<string>@ listPaintPresets() {
	array<string> names;
	FileList files(modProfile["formations"], "*.fp", false, false);
	for(uint i=0; i<files.length; ++i) {
		PaintPreset@ preset = readPresetFile(files.path[i]);
		if(preset is null || names.find(preset.name) >= 0) continue;
		// Only offer files that loadPaintPreset can actually find by this name.
		// Stray copies and renamed files must not create broken dropdown entries.
		string stem = presetStem(preset.name);
		if(files.path[i] == stem+".0.fp" || files.path[i] == stem+".1.fp")
			names.insertLast(preset.name);
	}
	names.sortAsc();
	return names;
}

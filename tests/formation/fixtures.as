// File storage is isolated in the C++ adapter, not the user's game profile.
class TestProfile {
	string opIndex(const string& folder) { return "/fixture/"+folder; }
}
TestProfile modProfile;
class FileList {
	array<string> path;
	FileList(const string& directory, const string& filter, bool recursive, bool directories) {
		path=fixtureList(directory);
	}
	uint get_length() const { return path.length; }
}

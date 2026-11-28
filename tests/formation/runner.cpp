// Headless bindings for the unchanged production scripts. Vector/quaternion
// arithmetic uses the game's C++ headers; JSON uses its bundled RapidJSON.
#include <angelscript.h>
#include <scriptarray.h>
#include <scriptstdstring.h>
#include <scriptmath.h>
#include <vec2.h>
#include <vec3.h>
#include <quaternion.h>
#include <rapidjson/document.h>
#include <rapidjson/writer.h>
#include <algorithm>
#include <cstddef>
#include <fstream>
#include <iostream>
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>

typedef vec3<double> V3;
typedef vec2<int> V2;
typedef quaternion<double> Q;
typedef rapidjson::Value J;

static void checked(int result) {
    if(result < 0) throw std::runtime_error("AngelScript registration failed: " + std::to_string(result));
}
static void message(const asSMessageInfo* msg, void*) {
    std::cerr << msg->section << ':' << msg->row << ':' << msg->col << ": " << msg->message << '\n';
}
static void require(bool condition, const std::string& text) {
    if(!condition) asGetActiveContext()->SetException(text.c_str());
}
template<class T> static T& self(asIScriptGeneric* g) { return *static_cast<T*>(g->GetObject()); }
template<class T> static T& arg(asIScriptGeneric* g, unsigned i=0) { return *static_cast<T*>(g->GetArgObject(i)); }
template<class T> static void result(asIScriptGeneric* g, const T& value) { g->SetReturnObject(const_cast<T*>(&value)); }
template<class T> static void construct(asIScriptGeneric* g) { new(g->GetObject()) T(); }
template<class T> static void copy(asIScriptGeneric* g) { new(g->GetObject()) T(arg<T>(g)); }
template<class T> static void assign(asIScriptGeneric* g) { self<T>(g)=arg<T>(g); g->SetReturnAddress(g->GetObject()); }
template<class T> static void add(asIScriptGeneric* g) { result(g,self<T>(g)+arg<T>(g)); }
template<class T> static void sub(asIScriptGeneric* g) { result(g,self<T>(g)-arg<T>(g)); }
static void v3(asIScriptGeneric* g) { new(g->GetObject()) V3(g->GetArgDouble(0),g->GetArgDouble(1),g->GetArgDouble(2)); }
static void v2(asIScriptGeneric* g) { new(g->GetObject()) V2(g->GetArgDWord(0),g->GetArgDWord(1)); }
static void scale(asIScriptGeneric* g) { result(g,self<V3>(g)*g->GetArgDouble(0)); }
static void divide(asIScriptGeneric* g) { result(g,self<V3>(g)/g->GetArgDouble(0)); }
static void negate(asIScriptGeneric* g) { result(g,-self<V3>(g)); }
static void normalized(asIScriptGeneric* g) { result(g,self<V3>(g).normalized(g->GetArgDouble(0))); }
static void normalize(asIScriptGeneric* g) { self<V3>(g).normalize(g->GetArgDouble(0)); g->SetReturnAddress(g->GetObject()); }
static void cross(asIScriptGeneric* g) { result(g,self<V3>(g).cross(arg<V3>(g))); }
static void dot(asIScriptGeneric* g) { g->SetReturnDouble(self<V3>(g).dot(arg<V3>(g))); }
static void length(asIScriptGeneric* g) { g->SetReturnDouble(self<V3>(g).getLength()); }
static void lengthSQ(asIScriptGeneric* g) { g->SetReturnDouble(self<V3>(g).getLengthSQ()); }
static void distance(asIScriptGeneric* g) { g->SetReturnDouble(self<V3>(g).distanceTo(arg<V3>(g))); }
static void distanceSQ(asIScriptGeneric* g) { g->SetReturnDouble(self<V3>(g).distanceToSQ(arg<V3>(g))); }
static void front(asIScriptGeneric* g) { result(g,V3::front(g->GetArgDouble(0))); }
static void right(asIScriptGeneric* g) { result(g,V3::right(g->GetArgDouble(0))); }
static void up(asIScriptGeneric* g) { result(g,V3::up(g->GetArgDouble(0))); }
static void qmul(asIScriptGeneric* g) { result(g,self<Q>(g)*arg<Q>(g)); }
static void qvec(asIScriptGeneric* g) { result(g,self<Q>(g)*arg<V3>(g)); }
static void qnorm(asIScriptGeneric* g) { self<Q>(g).normalize(g->GetArgDouble(0)); g->SetReturnAddress(g->GetObject()); }
static void qdot(asIScriptGeneric* g) { g->SetReturnDouble(self<Q>(g).dot(arg<Q>(g))); }
static void qaxis(asIScriptGeneric* g) { result(g,Q::fromAxisAngle(arg<V3>(g),g->GetArgDouble(1))); }
static double maximum(double a,double b) { return std::max(a,b); }
static double minimum(double a,double b) { return std::min(a,b); }
static double clamp(double v,double a,double b) { return std::max(a,std::min(v,b)); }
static int absInt(int v) { return v < 0 ? -v : v; }

static void mathBindings(asIScriptEngine* e) {
#define METHOD(t,d,f) checked(e->RegisterObjectMethod(t,d,asFUNCTION(f),asCALL_GENERIC))
#define GLOBAL(d,f) checked(e->RegisterGlobalFunction(d,asFUNCTION(f),asCALL_GENERIC))
#define CTOR(t,d,f) checked(e->RegisterObjectBehaviour(t,asBEHAVE_CONSTRUCT,d,asFUNCTION(f),asCALL_GENERIC))
    checked(e->RegisterObjectType("vec3d",sizeof(V3),asOBJ_VALUE|asOBJ_POD|asOBJ_APP_CLASS_CK));
    CTOR("vec3d","void f()",construct<V3>);
    CTOR("vec3d","void f(const vec3d& in)",copy<V3>);
    CTOR("vec3d","void f(double, double, double)",v3);
    checked(e->RegisterObjectProperty("vec3d","double x",offsetof(V3,x)));
    checked(e->RegisterObjectProperty("vec3d","double y",offsetof(V3,y)));
    checked(e->RegisterObjectProperty("vec3d","double z",offsetof(V3,z)));
    METHOD("vec3d","vec3d& opAssign(const vec3d& in)",assign<V3>);
    METHOD("vec3d","vec3d opAdd(const vec3d& in) const",add<V3>);
    METHOD("vec3d","vec3d opSub(const vec3d& in) const",sub<V3>);
    METHOD("vec3d","vec3d opMul(double) const",scale);
    METHOD("vec3d","vec3d opDiv(double) const",divide);
    METHOD("vec3d","vec3d opNeg() const",negate);
    METHOD("vec3d","vec3d normalized(double length = 1) const",normalized);
    METHOD("vec3d","vec3d& normalize(double length = 1)",normalize);
    METHOD("vec3d","vec3d cross(const vec3d& in) const",cross);
    METHOD("vec3d","double dot(const vec3d& in) const",dot);
    METHOD("vec3d","double get_length() const",length);
    METHOD("vec3d","double get_lengthSQ() const",lengthSQ);
    METHOD("vec3d","double distanceTo(const vec3d& in) const",distance);
    METHOD("vec3d","double distanceToSQ(const vec3d& in) const",distanceSQ);
    GLOBAL("vec3d vec3d_front(double length = 1)",front);
    GLOBAL("vec3d vec3d_right(double length = 1)",right);
    GLOBAL("vec3d vec3d_up(double length = 1)",up);
    checked(e->RegisterObjectType("vec2i",sizeof(V2),asOBJ_VALUE|asOBJ_POD|asOBJ_APP_CLASS_C|asOBJ_APP_CLASS_ALLINTS));
    CTOR("vec2i","void f()",construct<V2>);
    CTOR("vec2i","void f(int,int)",v2);
    checked(e->RegisterObjectProperty("vec2i","int x",offsetof(V2,x)));
    checked(e->RegisterObjectProperty("vec2i","int y",offsetof(V2,y)));
    METHOD("vec2i","vec2i opSub(const vec2i& in) const",sub<V2>);
    checked(e->RegisterObjectType("quaterniond",sizeof(Q),asOBJ_VALUE|asOBJ_POD|asOBJ_APP_CLASS_CK));
    CTOR("quaterniond","void f()",construct<Q>);
    CTOR("quaterniond","void f(const quaterniond& in)",copy<Q>);
    METHOD("quaterniond","quaterniond& opAssign(const quaterniond& in)",assign<Q>);
    METHOD("quaterniond","quaterniond opMul(quaterniond&) const",qmul);
    METHOD("quaterniond","vec3d opMul(const vec3d&) const",qvec);
    METHOD("quaterniond","quaterniond& normalize(double length = 1)",qnorm);
    METHOD("quaterniond","double dot(const quaterniond& in) const",qdot);
    checked(e->RegisterObjectProperty("quaterniond","vec3d xyz",offsetof(Q,xyz)));
    checked(e->RegisterObjectProperty("quaterniond","double w",offsetof(Q,w)));
    GLOBAL("quaterniond quaterniond_fromAxisAngle(const vec3d&,double)",qaxis);
    checked(e->RegisterGlobalFunction("double max(double,double)",asFUNCTION(maximum),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("double min(double,double)",asFUNCTION(minimum),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("double clamp(double,double,double)",asFUNCTION(clamp),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("int abs(int)",asFUNCTION(absInt),asCALL_CDECL));
}

// JSONNode handles follow the game's NOCOUNT lifetime: they belong to the tree.
static rapidjson::MemoryPoolAllocator<> allocator;
struct Output {
    std::string value;
    void Put(char c) { value += c; }
    void Flush() {}
};
struct Tree { int refs=1; rapidjson::Document doc; };
static std::map<std::string,std::string> fixtureFiles;
static bool failWrites=false;
static bool fileExists(const std::string& path) { return fixtureFiles.count(path)!=0; }
static void fixtureWrite(const std::string& path,const std::string& value) { fixtureFiles[path]=value; }
static void fixtureBlockWrites(bool value) { failWrites=value; }
static CScriptArray* fixtureList(const std::string& path) {
    auto* a=new CScriptArray(0,asGetActiveContext()->GetEngine()->GetTypeInfoByDecl("array<string>"));
    for(const auto& f:fixtureFiles)
        if(f.first.compare(0,path.size()+1,path+"/")==0 && f.first.size()>=3 && f.first.substr(f.first.size()-3)==".fp") {
            std::string name=f.first; a->InsertLast(&name);
        }
    return a;
}
static std::string pathJoin(const std::string& a,const std::string& b) { return a+"/"+b; }
static void treeFactory(asIScriptGeneric* g) { g->SetReturnAddress(new Tree()); }
static void treeGrab(asIScriptGeneric* g) { ++self<Tree>(g).refs; }
static void treeDrop(asIScriptGeneric* g) { if(--self<Tree>(g).refs==0) delete static_cast<Tree*>(g->GetObject()); }
static void treeRoot(asIScriptGeneric* g) { g->SetReturnAddress(&self<Tree>(g).doc); }
static void treeParse(asIScriptGeneric* g) { self<Tree>(g).doc.Parse<0>(arg<std::string>(g).c_str()); }
static void treeRead(asIScriptGeneric* g) { self<Tree>(g).doc.Parse<0>(fixtureFiles[arg<std::string>(g)].c_str()); }
static void treeWrite(asIScriptGeneric* g) {
    if(failWrites) return;
    Output output; rapidjson::Writer<Output> writer(output);
    self<Tree>(g).doc.Accept(writer); fixtureFiles[arg<std::string>(g)]=output.value;
}
static void treeString(asIScriptGeneric* g) {
    Output output; rapidjson::Writer<Output> writer(output);
    self<Tree>(g).doc.Accept(writer); result(g,output.value);
}
static void isArray(asIScriptGeneric* g) { g->SetReturnByte(self<J>(g).IsArray()); }
static void isNumber(asIScriptGeneric* g) { g->SetReturnByte(self<J>(g).IsNumber()); }
static void isObject(asIScriptGeneric* g) { g->SetReturnByte(self<J>(g).IsObject()); }
static void isString(asIScriptGeneric* g) { g->SetReturnByte(self<J>(g).IsString()); }
static void isInt(asIScriptGeneric* g) { g->SetReturnByte(self<J>(g).IsInt()); }
static void array(asIScriptGeneric* g) { self<J>(g).SetArray(); g->SetReturnAddress(g->GetObject()); }
static void object(asIScriptGeneric* g) { self<J>(g).SetObject(); g->SetReturnAddress(g->GetObject()); }
static void size(asIScriptGeneric* g) { g->SetReturnDWord(self<J>(g).Size()); }
static void at(asIScriptGeneric* g) {
    J& node=self<J>(g); unsigned index=g->GetArgDWord(0);
    if(!node.IsArray() || index>=node.Size()) { asGetActiveContext()->SetException("JSON index out of range"); return; }
    g->SetReturnAddress(&node[index]);
}
static void push(asIScriptGeneric* g) {
    J& node=self<J>(g); J value;
    node.PushBack(value,allocator); g->SetReturnAddress(&node[node.Size()-1]);
}
static void number(asIScriptGeneric* g) { g->SetReturnDouble(self<J>(g).GetDouble()); }
static void numberAssign(asIScriptGeneric* g) { self<J>(g).SetDouble(g->GetArgDouble(0)); g->SetReturnAddress(g->GetObject()); }
static void intAssign(asIScriptGeneric* g) { self<J>(g).SetInt(g->GetArgDWord(0)); g->SetReturnAddress(g->GetObject()); }
static void stringAssign(asIScriptGeneric* g) {
    const auto& value=arg<std::string>(g); self<J>(g).SetString(value.c_str(),value.size(),allocator);
    g->SetReturnAddress(g->GetObject());
}
static void getString(asIScriptGeneric* g) { result(g,std::string(self<J>(g).GetString())); }
static void getInt(asIScriptGeneric* g) { g->SetReturnDWord(self<J>(g).GetInt()); }
static void findMember(asIScriptGeneric* g) {
    auto* member=self<J>(g).FindMember(arg<std::string>(g).c_str());
    g->SetReturnAddress(member ? &member->value : nullptr);
}
static void getMember(asIScriptGeneric* g) {
    auto& node=self<J>(g); const auto& key=arg<std::string>(g);
    auto* member=node.FindMember(key.c_str());
    if(!member) { J value; node.AddMember(key.c_str(),allocator,value,allocator); member=node.FindMember(key.c_str()); }
    g->SetReturnAddress(&member->value);
}
static void jsonBindings(asIScriptEngine* e) {
    checked(e->RegisterObjectType("JSONNode",0,asOBJ_REF|asOBJ_NOCOUNT));
    checked(e->RegisterObjectType("JSONTree",0,asOBJ_REF));
    checked(e->RegisterObjectBehaviour("JSONTree",asBEHAVE_FACTORY,"JSONTree@ f()",asFUNCTION(treeFactory),asCALL_GENERIC));
    checked(e->RegisterObjectBehaviour("JSONTree",asBEHAVE_ADDREF,"void f()",asFUNCTION(treeGrab),asCALL_GENERIC));
    checked(e->RegisterObjectBehaviour("JSONTree",asBEHAVE_RELEASE,"void f()",asFUNCTION(treeDrop),asCALL_GENERIC));
    METHOD("JSONTree","JSONNode@ get_root()",treeRoot);
    METHOD("JSONTree","void parse(const string&)",treeParse);
    METHOD("JSONTree","void readFile(const string&)",treeRead);
    METHOD("JSONTree","void writeFile(const string&,bool pretty = false)",treeWrite);
    METHOD("JSONTree","string toString(bool pretty = false)",treeString);
    METHOD("JSONNode","bool isArray()",isArray);
    METHOD("JSONNode","bool isNumber()",isNumber);
    METHOD("JSONNode","bool isObject()",isObject);
    METHOD("JSONNode","bool isString()",isString);
    METHOD("JSONNode","bool isInt()",isInt);
    METHOD("JSONNode","JSONNode& makeArray()",array);
    METHOD("JSONNode","JSONNode& makeObject()",object);
    METHOD("JSONNode","uint size()",size);
    METHOD("JSONNode","JSONNode@ opIndex(uint)",at);
    METHOD("JSONNode","JSONNode& pushBack()",push);
    METHOD("JSONNode","double getNumber()",number);
    METHOD("JSONNode","JSONNode& opAssign(double)",numberAssign);
    METHOD("JSONNode","JSONNode& opAssign(int)",intAssign);
    METHOD("JSONNode","JSONNode& opAssign(const string& in)",stringAssign);
    METHOD("JSONNode","string getString()",getString);
    METHOD("JSONNode","int getInt()",getInt);
    METHOD("JSONNode","JSONNode@ findMember(const string&)",findMember);
    METHOD("JSONNode","JSONNode@ opIndex(const string&)",getMember);
    checked(e->RegisterGlobalFunction("bool fileExists(const string& in)",asFUNCTION(fileExists),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("void fixtureWrite(const string& in,const string& in)",asFUNCTION(fixtureWrite),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("void fixtureBlockWrites(bool)",asFUNCTION(fixtureBlockWrites),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("array<string>@ fixtureList(const string& in)",asFUNCTION(fixtureList),asCALL_CDECL));
    checked(e->RegisterGlobalFunction("string path_join(const string& in,const string& in)",asFUNCTION(pathJoin),asCALL_CDECL));
}

static std::string read(const std::string& path) {
    std::ifstream f(path.c_str());
    if(!f) throw std::runtime_error("Cannot open " + path);
    std::ostringstream out; out<<f.rdbuf(); return out.str();
}
int main(int argc,char** argv) {
    try {
        if(argc!=2) throw std::runtime_error("Usage: formation-tests REPO_ROOT");
        auto* engine=asCreateScriptEngine(ANGELSCRIPT_VERSION);
        checked(engine->SetMessageCallback(asFUNCTION(message),nullptr,asCALL_CDECL));
        engine->SetEngineProperty(asEP_ALLOW_UNSAFE_REFERENCES,1);
        engine->SetEngineProperty(asEP_USE_CHARACTER_LITERALS,1);
        engine->SetEngineProperty(asEP_ALLOW_MULTILINE_STRINGS,1);
        engine->SetEngineProperty(asEP_SCRIPT_SCANNER,1);
        engine->SetEngineProperty(asEP_ALTER_SYNTAX_NAMED_ARGS,1);
        RegisterScriptArray(engine,true);
        RegisterStdString(engine);
        RegisterStdStringUtils(engine);
        RegisterScriptMath(engine);
        mathBindings(engine); jsonBindings(engine);
        checked(engine->RegisterGlobalFunction("void require(bool,const string& in)",asFUNCTION(require),asCALL_CDECL));
        auto* module=engine->GetModule("formation-tests",asGM_ALWAYS_CREATE);
        const std::string design="class Design { Design@ original; string name; };";
        checked(module->AddScriptSection("test_design_binding",design.c_str()));
        for(const char* file : {"tests/formation/fixtures.as", "scripts/shared/formation_paint.as", "scripts/shared/flight_path.as",
                "scripts/gui/formation_presets.as", "tests/formation/order_fixtures.as",
                "scripts/server/orders/PaintedFlightOrder.as", "tests/formation/test_core.as",
                "tests/formation/test_presets.as", "tests/formation/test_order.as"}) {
            std::string content=read(std::string(argv[1])+"/"+file);
            // Resolve project-level imports as the game loader does. Keep line
            // numbers and all executable script text intact, including 'tidy'.
            for(const std::string import : {"import formation_paint;", "import orders.Order;", "import flight_path;"}) {
                auto at=content.find(import);
                if(at!=std::string::npos) content.replace(at,import.size(),import.size(),' ');
            }
            checked(module->AddScriptSection(file,content.c_str(),content.size()));
        }
        if(module->Build()<0) return 1;
        unsigned passed=0,failed=0;
        for(unsigned i=0;i<module->GetFunctionCount();++i) {
            auto* function=module->GetFunctionByIndex(i);
            if(std::string(function->GetName()).compare(0,5,"test_")!=0) continue;
            fixtureFiles.clear(); failWrites=false;
            auto* context=engine->CreateContext();
            checked(context->Prepare(function));
            int state=context->Execute();
            if(state==asEXECUTION_FINISHED) { ++passed; std::cout<<"PASS "<<function->GetName()<<'\n'; }
            else {
                ++failed;
                std::cerr<<"FAIL "<<function->GetName()<<": "<<(context->GetExceptionString()?context->GetExceptionString():"execution failed")<<'\n';
                if(context->GetExceptionFunction()) std::cerr<<"  "<<context->GetExceptionFunction()->GetDeclaration()<<':'<<context->GetExceptionLineNumber()<<'\n';
            }
            context->Release();
        }
        engine->ShutDownAndRelease();
        std::cout<<passed<<" passed, "<<failed<<" failed (production AngelScript)\n";
        return failed || !passed ? 1 : 0;
    }
    catch(const std::exception& error) { std::cerr<<error.what()<<'\n'; return 1; }
}

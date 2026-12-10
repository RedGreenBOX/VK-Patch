import com.android.tools.smali.baksmali.Baksmali;
import com.android.tools.smali.baksmali.BaksmaliOptions;
import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile;
import com.android.tools.smali.dexlib2.iface.ClassDef;
import com.android.tools.smali.smali.Smali;
import com.android.tools.smali.smali.SmaliOptions;
import java.io.*;
import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.zip.*;

/** Read-only helper for the bundled, hash-verified Apktool jar.
 * The Swift core has already checked the complete archive CRC and ownership
 * plan. Do not construct a rebuildable Apktool project or load APK code.
 */
public final class SelectiveAnalysis {
    private static final long MAX_DEX = 128L * 1024 * 1024;
    private static final long MAX_MANIFEST = 16L * 1024 * 1024;
    private static void require(boolean value, String message) throws IOException {
        if (!value) throw new IOException(message);
    }
    private static byte[] read(ZipFile zip, ZipEntry entry, long max) throws IOException {
        require(entry != null && !entry.isDirectory() && entry.getSize() >= 0 &&
            entry.getSize() <= max && entry.getCrc() >= 0, "Invalid ZIP entry size");
        int length = (int)entry.getSize();
        byte[] bytes = new byte[length];
        try (DataInputStream stream = new DataInputStream(zip.getInputStream(entry))) {
            stream.readFully(bytes);
            require(stream.read() == -1, "ZIP length mismatch");
        }
        CRC32 crc = new CRC32();
        crc.update(bytes);
        require(crc.getValue() == entry.getCrc(), "ZIP CRC mismatch");
        return bytes;
    }
    private static int word(byte[] b, int i) {
        return (b[i]&255) | ((b[i+1]&255)<<8) | ((b[i+2]&255)<<16) | ((b[i+3]&255)<<24);
    }
    private static DexBackedDexFile dex(byte[] b) throws IOException {
        require(b.length >= 112 && b[0]=='d' && b[1]=='e' && b[2]=='x' && b[3]==10 &&
            b[7]==0 && Set.of("035","037","038","039","040").contains(new String(b,4,3,StandardCharsets.US_ASCII)) &&
            word(b,32)==b.length && word(b,36)==112 && word(b,40)==0x12345678,
            "Unsupported DEX container; full decoder required");
        int count=word(b,96), offset=word(b,100);
        require(count>=0 && count<=65536 && offset>=0 && offset<=b.length &&
            count<=(b.length-offset)/32 && (count==0 || (offset>=112 && offset%4==0)), "Invalid class table");
        DexBackedDexFile file=new DexBackedDexFile(null,b);
        require(!file.supportsOptimizedOpcodes() && file.getClasses().size()==count, "Unsupported class inventory");
        return file;
    }
    private static BaksmaliOptions options() {
        BaksmaliOptions o=new BaksmaliOptions();
        // Keep the exact formatting configuration of Apktool 3.0.3.
        o.parameterRegisters=true; o.localsDirective=true; o.sequentialLabels=true;
        o.debugInfo=true; o.codeOffsets=false; o.accessorComments=false;
        o.allowOdex=false; o.deodex=false; o.implicitReferences=false;
        o.normalizeVirtualMethods=false; o.registerInfo=0;
        return o;
    }
    static void run(Path input, Path output, Set<String> owners, int jobs) throws IOException {
        require(jobs>=1 && jobs<=12 && !owners.isEmpty() && owners.size()<=4096 &&
            owners.stream().allMatch(s->s.length()<=1024 && s.matches("L[A-Za-z0-9_/$-]+;")), "Invalid owner plan");
        require(!Files.exists(output,LinkOption.NOFOLLOW_LINKS), "Output exists");
        Files.createDirectory(output);
        long total=0, selected=0;
        try (ZipFile zip = new ZipFile(input.toFile())) {
            List<String> names=new ArrayList<>();
            Set<String> all=new HashSet<>();
            for (ZipEntry e: Collections.list(zip.entries())) {
                String name=e.getName();
                require(all.add(name), "Duplicate ZIP entry");
                if (name.endsWith(".dex")) {
                    require(name.matches("classes(?:[2-9][0-9]*|1[0-9]+)?\\.dex"), "Nonstandard DEX path; full decoder required");
                    names.add(name);
                }
            }
            require(names.contains("classes.dex") && names.size()<=64, "Unsupported DEX inventory");
            Files.write(output.resolve("AndroidManifest.xml"),read(zip,zip.getEntry("AndroidManifest.xml"),MAX_MANIFEST),StandardOpenOption.CREATE_NEW);
            Collections.sort(names);
            for (String name: names) {
                ZipEntry entry=zip.getEntry(name);
                long heap=Runtime.getRuntime().maxMemory();
                require(entry.getSize()<=Math.min(MAX_DEX,heap/4), "DEX exceeds safe heap budget");
                DexBackedDexFile file=dex(read(zip,entry,MAX_DEX));
                List<String> targets=new ArrayList<>();
                Set<String> seen=new HashSet<>();
                for (ClassDef c: file.getClasses()) {
                    String type=c.getType();
                    require(seen.add(type), "Duplicate class definition");
                    if (owners.contains(type)) targets.add(type);
                }
                total+=seen.size(); selected+=targets.size();
                if (!targets.isEmpty()) {
                    String dir=name.equals("classes.dex")?"smali":"smali_"+name.substring(0,name.length()-4);
                    Path folder=Files.createDirectory(output.resolve(dir));
                    require(Baksmali.disassembleDexFile(file,folder.toFile(),Math.min(jobs,6),options(),targets), "Class disassembly failed");
                    try (var files=Files.walk(folder)) {
                        require(files.filter(f->Files.isRegularFile(f,LinkOption.NOFOLLOW_LINKS) && f.toString().endsWith(".smali")).count()==targets.size(),
                            "Incomplete class disassembly");
                    }
                }
                System.out.printf("DEX %s: %d/%d selected classes%n",name,targets.size(),seen.size());
            }
        }
        System.out.printf("Selective read-only analysis: %d/%d classes%n",selected,total);
    }
    private static void selfTest(Path root) throws IOException {
        Path source=Files.createDirectory(root.resolve("source"));
        for(String type: List.of("Primary","Secondary")) {
            Files.writeString(source.resolve(type+".smali"),".class public L"+type+";\n.super Ljava/lang/Object;\n"+
                ".method public static value()I\n    .locals 1\n    const/4 v0, 0x1\n    return v0\n.end method\n");
        }
        Path raw=root.resolve("classes.dex");
        SmaliOptions opts=new SmaliOptions();
        opts.apiLevel=23; opts.jobs=1; opts.outputDexFile=raw.toString();
        require(Smali.assemble(opts,source.toString()),"Fixture assembly failed");
        Path apk=root.resolve("input.apk");
        try(ZipOutputStream zip=new ZipOutputStream(Files.newOutputStream(apk))) {
            zip.putNextEntry(new ZipEntry("classes.dex")); Files.copy(raw,zip); zip.closeEntry();
            zip.putNextEntry(new ZipEntry("AndroidManifest.xml")); zip.write(new byte[]{3,0,8,0,8,0,0,0}); zip.closeEntry();
        }
        Path full=Files.createDirectory(root.resolve("full"));
        require(Baksmali.disassembleDexFile(dex(Files.readAllBytes(raw)),full.toFile(),1,options()),"Full decode failed");
        Path selected=root.resolve("selected");
        run(apk,selected,Set.of("LSecondary;","LMissing;"),1);
        require(!Files.exists(selected.resolve("smali/Primary.smali")) &&
            Files.mismatch(full.resolve("Secondary.smali"),selected.resolve("smali/Secondary.smali"))==-1 &&
            Files.size(selected.resolve("AndroidManifest.xml"))==8,"Selective/full result mismatch");
        System.out.println("SELECTIVE_ANALYSIS_SELF_TEST_OK");
    }
    public static void main(String[] args) throws Exception {
        if(args.length==2 && args[0].equals("--self-test")) { selfTest(Path.of(args[1])); return; }
        require(args.length==4,"Usage: input.apk output owners.txt jobs");
        Path plan=Path.of(args[2]);
        require(Files.size(plan)>0 && Files.size(plan)<=524288,"Invalid plan size");
        List<String> lines=Files.readAllLines(plan,StandardCharsets.UTF_8);
        Set<String> owners=new HashSet<>(lines);
        require(owners.size()==lines.size(),"Duplicate owner plan");
        run(Path.of(args[0]),Path.of(args[1]),owners,Integer.parseInt(args[3]));
    }
}

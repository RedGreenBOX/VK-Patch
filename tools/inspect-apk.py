#!/usr/bin/env python3
"""Read-only APK profile scanner. Python 3.9+, stdlib only; does not run APK code."""
import argparse, hashlib, json, re, struct, zipfile

FIELDS = {
 'Lcom/vk/api/generated/audio/dto/AudioAdsConfigDto;': ('music', {'sections','typesAllowed'}),
 'Lcom/vk/api/generated/video/dto/VideoAdsDto;': ('video', {'midrollPercents','sections'}),
 'Lcom/vk/api/generated/video/dto/VideoVideoAdsInstreamSectionsDto;': ('video', {'preroll','midroll','postroll'}),
 'Lcom/vk/api/generated/video/dto/VideoVideoAdsBannersDto;': ('video', {'overlay'}),
}
NEWS = 'Lcom/vk/api/generated/newsfeed/dto/'
CLIPS = 'Lcom/vk/api/generated/shortVideo/dto/'
FILTERS = {
 NEWS+'NewsfeedGenericResponseDto;': ('feed',[NEWS+'NewsfeedNewsfeedItemDto$NewsfeedItemAdsBlockDto;']),
 CLIPS+'ShortVideoRecomFeedDto;': ('clips',[CLIPS+'ShortVideoRecomFeedItemDto$ShortVideoFeedItemShortVideo'+suffix+'Dto;' for suffix in ('FloatingAd','MarketAd','MytargetSdkAd','MytargetSdkCarousel','MytargetSdkPromo','MytargetSdkStatic','MytargetSdkVideo','StaticAd')]),
}
SDK = {'load()V','loadFromBid(Ljava/lang/String;)V'}

def scan_dex(b, filename):
    if b[:4] != b'dex\n': raise ValueError('Invalid DEX magic')
    u=lambda o:struct.unpack_from('<I',b,o)[0]
    h=lambda o:struct.unpack_from('<H',b,o)[0]
    def leb(o):
        value=0
        for shift in range(0,35,7):
            c=b[o];o+=1;value|=(c&127)<<shift
            if c<128:return value,o
        raise ValueError('Invalid ULEB128')
    sn,so,tn,to,pn,po,fn,fo,mn,mo,cn,co=struct.unpack_from('<12I',b,56)
    ss=[]
    for i in range(sn):
        _,o=leb(u(so+4*i));ss.append(b[o:b.index(0,o)].decode('utf-8','replace'))
    ts=[ss[u(to+4*i)] for i in range(tn)]
    def proto(i):
        o=po+12*i;a=u(o+8)
        return '('+(''.join(ts[h(a+4+2*j)] for j in range(u(a))) if a else '')+')'+ts[u(o+4)]
    for i in range(cn):
        o=co+i*32;cls=ts[u(o)];data=u(o+24)
        if not data or (cls not in FIELDS and cls not in FILTERS and cls!='Lcom/my/target/ads/MyTargetView;'):continue
        counts=[]
        for j in range(4):v,data=leb(data);counts.append(v)
        for j in range(sum(counts[:2])):_,data=leb(data);_,data=leb(data)
        for cnt in counts[2:]:
            mid=0
            for j in range(cnt):
                d,data=leb(data);mid+=d;access,data=leb(data);code,data=leb(data);o=mo+8*mid
                name=ss[u(o+4)];sig=proto(h(o+2))
                if not code or access & (0x100|0x400|0x20|0x20000|0x8):continue
                size=u(code+12)
                base={'dex':filename,'class':cls,'method':name+sig,'code_units':size}
                if (cls in FIELDS or cls in FILTERS) and sig=='()Ljava/util/List;' and size==3 and h(code)==2 and h(code+2)==1 and h(code+16)==0x1054 and h(code+20)==0x0011:
                    f=h(code+18);off=fo+8*f;owner=ts[h(off)];typ=ts[h(off+2)];field=ss[u(off+4)]
                    if cls in FIELDS:
                        category,allowed=FIELDS[cls]
                        if owner==cls and typ=='Ljava/util/List;' and field in allowed:
                            yield {**base,'category':category,'field':field,'evidence':'iget-object v0,p0; return-object v0'}
                    elif owner==cls and typ=='Ljava/util/List;' and field=='items':
                        category,excluded=FILTERS[cls]
                        public={ts[u(co+k*32)] for k in range(cn) if u(co+k*32+4)&1}
                        if set(excluded)<=public:
                            yield {**base,'category':category,'field':field,'excluded_classes':excluded,'evidence':'trivial items getter; excluded public DTO classes defined in same DEX'}
                elif cls=='Lcom/my/target/ads/MyTargetView;' and name+sig in SDK:
                    yield {**base,'category':'banners','evidence':'concrete SDK method; runtime effect untested'}

def main():
    parser=argparse.ArgumentParser();parser.add_argument('apk');args=parser.parse_args()
    sha=hashlib.sha256()
    with open(args.apk,'rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''):sha.update(chunk)
    with zipfile.ZipFile(args.apk) as z:
        dex=[n for n in z.namelist() if re.fullmatch(r'classes\d*\.dex',n)]
        matches=[x for n in dex for x in scan_dex(z.read(n),n)]
        result={'sha256':sha.hexdigest(),'entries':len(z.infolist()),'dex_count':len(dex),'dex_bytes':sum(z.getinfo(n).file_size for n in dex),'abis':sorted({n.split('/')[1] for n in z.namelist() if n.startswith('lib/') and n.endswith('.so')}),'matches':matches,'note':'Static scan only; does not prove ad removal or runtime compatibility.'}
    print(json.dumps(result,ensure_ascii=False,indent=2))
if __name__=='__main__':main()

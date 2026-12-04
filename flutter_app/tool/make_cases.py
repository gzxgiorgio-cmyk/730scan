import json,random,sys
random.seed(730)
seeds=json.load(open(__import__('os').path.join(__import__('os').path.dirname(__file__),'..','test','fixtures','receipts_seed.json')))
subs=[('O','0'),('0','O'),('I','1'),('1','I'),('l','1'),('S','5'),('5','S'),('B','8'),(',','.'),('.',','),('E','€'),('a','à'),('i','ì'),(' ',''),(' ','  ')]
def noise(t,k):
    t=list(t)
    for _ in range(k):
        if not t: break
        i=random.randrange(len(t)); r=random.random()
        if r<0.5:
            a,b=random.choice(subs)
            if t[i]==a: t[i]=b
            else:
                j=random.randrange(len(t))
                t[j]=random.choice('0123456789OISBlo.,:/- €%')
        elif r<0.65: del t[i]
        elif r<0.8: t.insert(i,random.choice(' .,/'))
        elif r<0.9 and t[i]=='\n': t[i]=' '
        else: t.insert(i,'\n')
    return ''.join(t)
def morph(t):
    r=random.random()
    if r<0.2: t=t.lower()
    elif r<0.3: t=t.upper()
    if random.random()<0.2: t=t.replace('/2026','/26')
    if random.random()<0.15: t=t.replace('/11/2026',' novembre 2026').replace('/10/2026',' ottobre 2026')
    if random.random()<0.15: t=t.replace(',',', ',1)
    if random.random()<0.1: t=t.replace(' 18,40',' 618,40')
    if random.random()<0.1: t=t.replace('\n',' \n')
    return t
cases=[]
for s in seeds:
    cases.append({'text':s['text'],'known':s['known'],'year':2026})
    cases.append({'text':s['text'],'known':['RSSMRA80A01L219X','RSSNNA82C41L219Q','RSSLCU12M15L219Z'],'year':2026})
for n in range(int(sys.argv[1])):
    s=random.choice(seeds)
    t=morph(noise(s['text'],random.randint(0,25)))
    if random.random()<0.2:
        o=random.choice(seeds)['text'].split('\n'); t+= '\n'+'\n'.join(random.sample(o,min(3,len(o))))
    kn=random.choice([[],s['known'],['RSSMRA80A01L219X','RSSNNA82C41L219Q']])
    cases.append({'text':t,'known':kn,'year':random.choice([2025,2026,2027])})
json.dump(cases,open('cases.json','w'),ensure_ascii=False)
print(len(cases))

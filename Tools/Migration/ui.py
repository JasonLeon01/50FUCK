from source import *
def control(name,kind,x,y,w=0,h=0,ax=0,ay=0,z=1,**props):
    return dict(name=name,controlId='Engine.'+kind,properties=props,editor={},children=[],
        slot=dict(anchors=dict(min=[0,0],max=[0,0]),offsets=dict(left=x,top=y,right=w,bottom=h),
                  alignment=[ax,ay],autoSize=not w,zOrder=z))
def label(name,x,y,size,align=0,**extra):
    return control(name,'PlainText',x,y,ax=align,ay=.5,characterSize=size,text='',z=3,**extra)
def picture(name,file,x,y,w,h,button=False,**props):
    return control(name,'Button' if button else 'Image',x,y,w,h,texture='/Game/Assets/'+file,**props)
def dimensions(view,w,h):
    view['designSize']=dict(width=w,height=h)
    view['root']['properties']['size']=[w,h]
title=read('Data/UI/Title.json')
dimensions(title,768,480)
back,panel=title['root']['children'][:2]
back['properties']['texture']='/Game/Assets/System/TowerTitle.png'
panel['slot']['offsets']['top']=48
title['root']['children']=[back,panel]
for name,x,y,size,gray,align in [('TowerName',320,140,64,155,.5),('Theme',520,190,36,35,.5),('Sponsor',766,463,24,255,1)]:
    title['root']['children'].append(label(name,x,y,size,align,fillColor=[gray]*3+[255],outlineColor=[0,0,0,255],outlineThickness=1,bold=True,italic=name!='TowerName'))
write('Data/UI/Title.json',title)
cmd=read('Data/UI/Parts/Title/CommandWindow.json')
def resize(node):
    if 'size' in node['properties']:
        size=node['properties']['size']
        if size[0]==256:size[0]=192
        if size[0]==224:size[0]=160
    for c in node['children']:resize(c)
resize(cmd['root'])
dimensions(cmd,192,160)
write('Data/UI/Parts/Title/CommandWindow.json',cmd)
for icon in ['marker','marking_btn','MotaMapIndex']:
    asset('Graphics/Titles/'+icon+'.png','System/'+icon+'.png')
hud=read('Data/UI/PlayerAttrHUD.json')
dimensions(hud,768,480)
nodes=[picture('Backdrop','System/statusBackground.png',0,0,768,480),
       label('Floor',96,70,18,.5),label('Failures',36,434,16)]
for i,key in enumerate(['HP','ATK','DEF','GOLD']):nodes.append(label(key,160,108+28*i,17,1))
for i,key in enumerate(['Sword','Shield']):
    nodes.append(label(key,666,70+58*i,20,.5))
    nodes.append(picture(key+'Icon','Icons/Tower/'+['104-01Weapon','104-09Shield'][i]+'.png',704,56+58*i,32,32))
for i in range(56):
    nodes.append(picture('Key'+str(i+1),'System/statusKeys.png',631+i%8*14,167+i//8*19,16,16,textureRect=[0,0,16,16]))
for i,idx in enumerate([4,5,12,49,51,9,19,13,21,22,50,6,16,8,20]):
    x=39+40*(i%3);y=227+36*(i//3)
    nodes.append(picture('Slot'+str(i+1),f'Icons/Tower/{idx:03}.png',x,y,32,32,True))
    nodes.append(label('Count'+str(i+1),x+37,y+27,16,1,outlineThickness=1,outlineColor=[0,0,0,255]))
nodes.extend([label('ItemName',687,310,18,.5),label('ItemDetail',631,363,15),
              picture('Selection','System/MotaMapIndex.png',0,0,32,32,visible=False),
              picture('Mark','System/marking_btn.png',121,422,38,24,True,textureRect=[0,0,38,24])])
for i in range(10):nodes.append(picture('Marker'+str(i+1),'System/marker.png',0,0,32,32,visible=False))
for name,x,y,w,h in [('Shop',640,417,26,24),('Save',674,415,28,28),('Load',708,415,28,28)]:
    nodes.append(picture(name,'System/statusBackground.png',x,y,w,h,True,textureRect=[x,y,w,h]))
hud['root']['children']=[control('Status','Canvas',0,0,768,480,size=[768,480]),label('Countdown',596,24,32,.5)]
hud['root']['children'][0]['children']=nodes
write('Data/UI/PlayerAttrHUD.json',hud)

"""Deterministic authored layouts. JSON is shared by Swift authority and Godot art."""
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1] / 'GodotGame/maps'
root.mkdir(parents=True, exist_ok=True)

def layout(training=False):
    tiles = ['groundB'] * 4096
    def rect(x,y,w,h,t):
        for row in range(max(1,y),min(63,y+h)):
            for col in range(max(1,x),min(63,x+w)): tiles[row*64+col]=t
    if training:
        for y in [24,32,40]: rect(4,y,55,3,'road')
        for x in [8,24,40,54]: rect(x,8,3,48,'road')
        rect(42,8,10,11,'forest');rect(4,46,13,10,'forest')
        rect(43,46,10,8,'water');rect(22,18,3,7,'wall')
        # Both nearby targets face north. From the firing mark, the south
        # one presents its nose and the north one presents its rear.
        rect(6,30,1,5,'rock')
        spawns=[(12,32),(30,32),(12,39),(12,25)]
        pickups=[(9,32),(15,35),(12,28)]
        pillboxes=[(18,27)]
    else:
        # Three wide passages through a granite ridge, with an exposed center route.
        for y in range(1,63):
            center=31+(y//7)%3-1
            rect(center-2,y,5,1,'rock')
        for x,y in [(5,36),(47,19)]: rect(x,y,11,9,'water')
        for x,y,w,h in [(15,5,9,8),(39,51,10,9),(4,23,9,9),(49,36,10,10)]:
            for row in range(y,y+h):
                for col in range(x,x+w):
                    if (col*7+row*11)%9<7:rect(col,row,1,1,'forest')
        for x,y in [(19,23),(38,35)]:
            rect(x,y,8,9,'groundA')
            rect(x,y,8,1,'wall');rect(x,y+8,8,1,'wall')
            rect(x,y,1,9,'wall');rect(x+7,y,1,9,'wall')
            rect(x+2,y,4,1,'road');rect(x+2,y+8,4,1,'road')
        for y in [14,32,51]:rect(3,y,58,4,'road')
        for x in [9,51]:rect(x,4,4,56,'road')
        for x,y in [(24,11),(35,18),(23,37),(35,29),(24,48),(35,55)]:rect(x,y,4,1,'barricade')
        rect(15,42,9,6,'mud');rect(40,8,9,5,'mud')
        spawns=[(10,12),(53,51),(10,51),(53,12)]
        pickups=[(16,16),(47,51),(16,51),(47,16),(25,33),(38,33),(18,29),(45,40)]
        pillboxes=[(24,22),(39,41),(22,43),(41,20)]
    for x,y in spawns:rect(x-2,y-2,5,5,'road')
    for x,y in pillboxes+pickups:rect(x-1,y-1,3,3,'groundA')
    for y in range(64):
        for x in range(64):
            if x in [0,63] or y in [0,63]:tiles[y*64+x]='rock'
    points=lambda pairs:[{'x':x+0.5,'y':y+0.5} for x,y in pairs]
    return dict(width=64,height=64,terrain=tiles,spawnPoints=points(spawns),pickupSpawnPoints=points(pickups),pillboxSpawnPoints=points(pillboxes))

for name, training in [('canyon_pass',False),('training_ground',True)]:
    (root/(name+'.json')).write_text(json.dumps(layout(training),separators=(',',':'))+'\n')

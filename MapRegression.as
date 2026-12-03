package {
    import flash.display.Bitmap;
    import flash.display.MovieClip;
    import flash.display.StageScaleMode;
    import flash.events.MouseEvent;
    import flash.filesystem.File;
    import flash.filesystem.FileMode;
    import flash.filesystem.FileStream;
    import flash.geom.Point;
    import flash.system.ApplicationDomain;
    import flash.utils.Timer;

    // Run only by the release smoke check; never creates a game session.
    public final class MapRegression {
        public static function checkRotation(note:Function):void {
            var target:Object = {dataLeaf:{intHP:100}, objData:{strMonName:"Fixture"},pMC:{}};
            var player:Object = {dataLeaf:{intHP:100,sta:{}},target:null};
            var used:Array = [];
            var bar:Array = [null,{id:2,isOK:true,cd:0,ts:0},{id:3,isOK:true,cd:0,ts:0},
                             {id:4,isOK:true,cd:0,ts:0},{id:5,isOK:true,cd:0,ts:0}];
            var world:Object = {myAvatar:player,strMapName:"fixture",strFrame:"Enter",actions:{active:bar},
                GCD:0,GCDTS:0,testAction:function(skill:Object):void { used.push(skill.id); }};
            var game:Object = {world:world,sfc:{myUserName:"One"}};
            var healer:Object = {ItemID:"11",CharItemID:"101",sType:"Class",sName:"Healer",bEquip:"1"};
            var mage:Object = {ItemID:22,CharItemID:"202",sES:"ar",sName:"Mage",bEquip:0};
            player.items = [healer,mage,{ItemID:11,sName:"Healer",sES:"ar"},
                            {ItemID:33,sType:"Armor",sES:"co",sName:"Robe",bEquip:1}];
            player.bank = [{ItemID:44,sType:"Class",sName:"Banked"}];
            var bag:SkillBag = new SkillBag(); var first:Object = bag.snapshot(game);
            var sid:uint = first.session;
            var state:String;
            var walking:int;
            var candidates:Array = [target];
            world.getMonstersByCell = function(frame:String):Array { return frame == "Enter" ? candidates : []; };
            world.setTarget = function(unit:Object):void { player.target = unit; };
            world.approachTarget = function():void { walking++; };
            var bot:SkuaRotation = new SkuaRotation(function():Object { return game; },
                function(text:String,on:Boolean):void { state = text; },bag);
            function step(slot:int, rules:Array=null, wait:Boolean=true, match:String="all"):Object {
                return {slot:slot,rules:rules || [],wait:wait,match:match};
            }
            function play(slots:Array, auto:Boolean):void {
                var steps:Array=[];
                for each (var n:int in slots) steps.push(step(n));
                bot.start(steps,auto,"11",sid);
            }
            function need(ok:Boolean, description:String):void {
                if (!ok) throw new Error("Rotation check: " + description + " (" + state + ")");
            }
            try {
                play([],false); need(!bot.running,"empty order");
                play([6],false); need(!bot.running,"invalid slot");
                play([3,2,3],false);
                need(bot.running && !used.length && !walking,"manual target");
                player.target = {dataLeaf:{intHP:100},objData:{strUsername:"Fixture"},pMC:{}};
                bot.tick(); need(!used.length,"ignore player target");
                player.target = target;
                world.GCD = 10000; world.GCDTS = new Date().time;
                bot.tick(); need(!used.length && walking == 1,"approach manually selected target while respecting cooldown");
                world.GCD = 0;
                bar[2].ts = new Date().time; bar[2].cd = 10000;
                bot.tick(); need(!used.length,"skill cooldown");
                bar[2].ts = 0;
                bot.tick(); bot.tick(); bot.tick();
                need(used.join(",") == "3,2,3","ordered repeat");
                world.strFrame = "Exit"; bot.tick();
                need(!bot.running && used.length == 3,"room change");
                world.strFrame = "Enter"; player.target = null; candidates = [];
                play([2,4],true); need(bot.running && walking == 1,"wait for respawn");
                candidates = [target]; bot.tick(); need(player.target === target && walking == 2,"auto target");
                bar[1].lock = true; bot.tick(); need(used[3] === 4,"skip locked slot");
                player.dataLeaf.intHP = 0; bot.tick(); need(!bot.running,"stop on death");
                player.dataLeaf.intHP = 100; play([5],false);
                game.world = null; bot.tick(); need(!bot.running,"logout");
                game.world = world; sid=bag.session(game); play([5],false); need(bot.running,"restart after login"); bot.stop();
                var count:int = used.length; bot.tick(); need(!bot.running && used.length == count,"manual stop");
                need(first.classes.length == 2 && first.classes[0].id == "11" && first.classes[1].id == "22" &&
                     first.equipped == "11" && !SkillBag.owned(player,"44"),"bag excludes bank, cosmetics and duplicates");
                var aura:Object = {kind:"aura",who:"self",name:"  Focus ",op:"stacks",value:3};
                var missing:Object = {kind:"aura",who:"target",name:"Seal",op:"missing"};
                var hp:Object = {kind:"hp",who:"self",op:"below",value:60};
                var mp:Object = {kind:"mp",who:"target",op:"above",value:30};
                var stacked:Object = step(3,[aura,missing,hp,mp]);
                player.target=target; player.dataLeaf.intHP=50; player.dataLeaf.intHPMax=100;
                target.dataLeaf.intMP=4; target.dataLeaf.intMPMax=10;
                world.uoTree={one:{hudAuras:{FOCUS:{n:3,end:0}}}};
                need(!SkillRules.allows(stacked,game,target),"missing aura data cannot match absence");
                target.dataLeaf.hudAuras={};
                need(SkillRules.valid([stacked]) && SkillRules.allows(stacked,game,target),"self stacks, target absence and resources");
                target.dataLeaf.hudAuras.Seal={n:1,persist:true};
                need(!SkillRules.allows(stacked,game,target) && SkillRules.allows(step(2,[missing,hp],true,"any"),game,target),"all or any");
                delete target.dataLeaf.hudAuras.Seal;
                world.uoTree.one.hudAuras.FOCUS.end=1;
                need(!SkillRules.allows(step(3,[aura]),game,target),"expired HUD aura");
                delete world.uoTree.one.hudAuras;
                world.uoTree.one.auras=[{nam:"Focus",val:4,e:0}];
                need(SkillRules.allows(stacked,game,target),"raw aura fallback");
                world.uoTree.one.hudAuras={FOCUS:{n:2,end:0}};
                world.uoTree.one.auras=[{nam:"Focus",val:1.5},{nam:"FOCUS",val:1.5},{nam:"Focus",val:10,e:1}];
                need(SkillRules.allows(stacked,game,target),"compare HUD stacks with summed active values");
                world.uoTree.one.hudAuras.FOCUS.n=4; world.uoTree.one.auras=[{nam:"Focus",val:1}];
                need(SkillRules.allows(stacked,game,target),"larger HUD count wins");
                delete world.uoTree.one.hudAuras;
                world.uoTree.one.auras[0].e=1;
                need(!SkillRules.allows(stacked,game,target),"expired raw aura");
                need(!SkillRules.valid([step(3,[{kind:"aura",who:"target",name:"",op:"missing"}])]),"blank aura rejected");
                need(!SkillRules.valid([step(3,[{kind:"hp",who:"self",op:"below",value:110}])]),"invalid percent rejected");
                bar[1].lock=false; bar[2].ts=new Date().time; bar[2].cd=50000;
                count=used.length;
                var readyStep:Object=step(4,[aura],false);
                readyStep.rulesEnabled=false;
                bar[2].isOK=false;
                bot.start([step(3,[],true),readyStep],false,"11",sid);
                need(used.length==count && state=="Waiting for cooldown","on holds the current cooling slot");
                bar[2].isOK=true; bar[2].ts=0;
                bot.tick(); need(used.length==count+1 && used[count]===3,"on resumes on the same slot");
                bot.stop(); bar[2].ts=new Date().time;
                bar[3].ts=new Date().time; bar[3].cd=50000;
                bot.start([step(3,[],false),readyStep],false,"11",sid);
                need(used.length==count+1 && bot.running,"off waits only when nothing is ready");
                bar[3].ts=0; bot.tick();
                need(used.length==count+2 && used[count+1]===4,"off uses the next ready slot with disabled conditions");
                bar[2].ts=0; bot.tick();
                need(used.length==count+3 && used[count+2]===3,"off revisits the skipped slot");
                bot.stop(); bar[2].ts=new Date().time;
                count=used.length; bot.start([stacked,step(3,[],false),step(4)],false,"11",sid);
                need(used.length==count+1 && used[count]===4,"skip unmet conditions and cooling skill");
                game.sfc.myUserName="Two"; bot.tick();
                need(!bot.running && used.length==count+1,"same avatar, switched account stops");
                player.objData={strUsername:"One"};
                need(bag.snapshot(game).classes.length==0,"stale avatar hidden during account transition");
                player.objData.strUsername="Two"; player.items=[mage]; var second:Object=bag.snapshot(game);
                need(second.session!=sid && second.classes.length==1 && second.classes[0].id=="22","different account bag");
                bot.start([step(3)],false,"11",second.session); need(!bot.running,"cannot start unowned class");
                bot.start([step(3)],false,"22",sid); need(!bot.running,"stale class picker rejected");
                var equips:int=0; world.sendEquipItemRequest=function(item:Object):void {if(item===mage) equips++;};
                bot.start([step(4)],false,"22",second.session);
                need(bot.running && equips==1 && used.length==count+1,"one equip request and no cast");
                mage.bEquip=1; bot.tick();
                need(used.length==count+1,"wait for new hotbar");
                bar[1]={id:12,isOK:true,ts:0,cd:0}; bot.tick();
                need(used.length==count+2 && used[used.length-1]===4,"confirmed hotbar and class");
                mage.bEquip=0; bot.tick(); need(!bot.running,"changing class stops");
                checkTiming();
                note("TIMING_CHECK passed: target resets, delay, cooldown timeout and cancellation");
                checkDestinations();
                note("JUMP_CHECK passed: travel-only mob jumps, no combat or rejoin, native exits and settled bookmark pad");
                note("MAP_TOOLS_CHECK passed: class ability names, room and pad, map-wide spawns, travel and cancellation");
                note("PROFILE_CHECK passed: bag isolation, shared class keys, equip acknowledgement, aura stacks/expiry, HP/MP, all/any and skip");
                checkResourceRules();
                note("STEP_CHECK passed: wait on/off, use the next ready skill, retry a skipped slot and disabled conditions");
                note("RULE_CHECK passed: inclusive points/percent, party membership and room, named aura stacks and saved rule modes");
                note("BOT_CHECK passed: right edge controls, ordered skills, targeting, cooldowns and stop");
            } finally { bot.dispose(); }
        }

        private static function checkTiming():void {
            var t:Number=0, casts:Array=[];
            var wolf:Object={objData:{strMonName:"Wolf",MonMapID:5},dataLeaf:{intHP:10},pMC:{}};
            var twin:Object={objData:{strMonName:"Wolf",MonMapID:6},dataLeaf:{intHP:10},pMC:{}};
            var player:Object={objData:{strUsername:"One"},items:[{ItemID:11,sType:"Class",sName:"A",bEquip:1}],
                dataLeaf:{intHP:100},target:wolf};
            var bar:Array=[null,{id:2,isOK:true,ts:0,cd:0},{id:3,isOK:true,ts:0,cd:0}];
            var w:Object={myAvatar:player,strMapName:"fixture",strFrame:"r1",actions:{active:bar},GCDTS:0,GCD:0,
                approachTarget:function():void{},testAction:function(skill:Object):void{casts.push(skill.id);}};
            var game:Object={world:w,sfc:{myUserName:"One"}}, bag:SkillBag=new SkillBag();
            var bot:SkuaRotation=new SkuaRotation(function():Object{return game;},function(msg:String,on:Boolean):void{},bag,function():Number{return t;});
            var first:Object={slot:2,wait:true,rules:[],match:"all"}, second:Object={slot:3,wait:false,rules:[],match:"all"};
            function expect(value:Boolean, msg:String):void { if (!value) throw new Error("Skill timing: "+msg); }
            try {
                bot.start([first,second],false,"11",bag.session(game),true);
                player.target={objData:wolf.objData,dataLeaf:wolf.dataLeaf,pMC:{}};
                bot.tick(); player.target=twin; bot.tick();
                expect(casts.join()=="2,3,2","use the spawn ID for target changes");
                player.target=null; bot.tick(); player.target=twin; bot.tick();
                expect(casts.join()=="2,3,2,2","restart after losing the target"); bot.stop();
                casts.length=0; player.target=wolf; bot.start([first,second],false,"11",bag.session(game));
                player.target=twin; bot.tick(); expect(casts.join()=="2,3","old sets keep their position"); bot.stop();
                casts.length=0; bar[1].ts=new Date().time; bar[1].cd=50000;
                bot.start([first,second],false,"11",bag.session(game),false,100);
                t=99; bot.tick(); expect(casts.length==0,"cooldown limit is in milliseconds");
                t=100; bot.tick(); expect(casts.join()=="3","skip the timed out step"); bot.stop();
                casts.length=0; first.delayMs=100; bar[1].ts=0;
                bot.start([first,second],false,"11",bag.session(game));
                t=199; bot.tick(); expect(!casts.length,"delay before ready cast");
                player.target=wolf; bot.tick(); t=200; bot.tick(); expect(!casts.length,"a new target starts its own delay");
                t=299; bot.tick(); expect(casts.join()=="2","delay finishes on the selected target");
                bot.tick(); bot.tick(); bot.stop(); t=600; bot.tick(); expect(casts.join()=="2,3","stop cancels a pending cast");
                first.delayMs=-1; expect(!SkillRules.valid([first]),"reject invalid saved timing");
            } finally { bot.dispose(); }
        }

        private static function checkDestinations():void {
            function expect(ok:Boolean, name:String):void {
                if (!ok) throw new Error("Map tools: " + name);
            }
            var player:Object = {items:[{ItemID:11,sName:"Mage",sType:"Class",bEquip:1},
                {ItemID:22,sName:"Healer",sType:"Class",bEquip:0}],objData:{strUsername:"Player"}};
            var game:MovieClip = new MovieClip();
            var bar:Array = [null,{nam:"Blue Impact"},{nam:"Two"},{nam:"Three"},{nam:"Four"}];
            var w:Object = {strAreaName:"fixture-1234",strMapName:"fixture",strFrame:"Enter",strPad:"Spawn",
                actions:{active:bar},myAvatar:player,mondefMap:{"3":{strMonName:"Wolf"}},
                monmap:[{MonMapID:5,MonID:3,strFrame:"r1",strPad:"Right"},{MonMapID:6,MonID:3,strFrame:"Enter"}]};
            game.world = w; game.sfc = {myUserName:"Player"};
            var bag:SkillBag = new SkillBag();
            expect(bag.snapshot(game).classes[1].skills[0]=="Blue Impact","button one reads the first class skill");
            player.items[0].bEquip=0; player.items[1].bEquip=1;
            expect(!bag.snapshot(game).classes[0].skills,"old bar never labeled with the incoming class");
            bar[1]={nam:"Heal"};
            expect(bag.snapshot(game).classes[0].skills[0]=="Heal","new class bar");
            var wolf:Object = {objData:{MonMapID:5,strMonName:"Wolf"},dataLeaf:{strFrame:"r1",intHP:10},pMC:{}};
            w.monsters = [wolf];
            var mobs:Array = MapDestinations.mobs(w);
            expect(mobs.length==2 && mobs[1].id=="5" && mobs[1].pad=="Right","spawn list merges by ID and keeps known pad");
            var nav:MapDestinations = new MapDestinations();
            var jumps:Array=[], joins:Array=[];
            var mobStops:int=0;
            w.autoActionTimer={running:true};
            player.target=wolf;
            w.cancelTarget=function():void { mobStops++; player.target=null; w.autoActionTimer.running=false; };
            w.moveToCell=function(c:String,p:String,local:Boolean):void { jumps.push([c,p,local].join("/")); };
            w.gotoTown=function(a:String,c:String,p:String):void { joins.push([a,c,p].join("/")); };
            function unexpected(...args):void { throw new Error("Mob navigation entered combat, chased a monster or looked up a player"); }
            w.getMonstersByCell=w.setTarget=w.testAction=w.autoAttack=w.walkToPoint=w.approachTarget=w.getUsersByCell=w["goto"]=unexpected;
            var door:MovieClip=new MovieClip();
            door.tCell="r1"; door.tPad="Right"; door.enabled=true;
            game.addChild(door);
            var clicks:int=0;
            door.addEventListener(MouseEvent.CLICK,function(event:MouseEvent):void { clicks++; });
            w.arrEvent=[door];
            nav.observe(game,0);
            var mark:Object={area:w.strAreaName,cell:"r1",pad:"left"};
            nav.begin(game,{area:"FIXTURE-1234",cell:"stale"},"5",10);
            expect(clicks==1 && !joins.length && !jumps.length && nav.active,"first visit uses the available in-map control without rejoining");
            expect(mobStops==1 && player.target==null && !w.autoActionTimer.running,"stop existing combat before the jump");
            nav.observe(game,20); expect(clicks==1 && nav.active,"one request while waiting");
            w.strFrame="r1"; w.strPad="Right"; w.monsters=[];
            expect(!nav.observe(game,25) && !nav.active && nav.bookmark(game).pad=="Right","arrive at the chosen spawn cell without a live monster");
            w.monsters=[wolf];

            var pad:Pad_1=new Pad_1(); pad.name="Left";
            w.map={currentLabel:"Enter",isPlaying:true,numChildren:1,getChildAt:function(i:int):Object{return pad;}};
            nav.begin(game,mark,null,30); nav.observe(game,31);
            expect(!jumps.length && nav.active,"wait for the saved cell to appear");
            w.map.currentLabel="r1"; nav.observe(game,32); nav.observe(game,33); nav.observe(game,34);
            expect(jumps.join()=="r1/Left/false","use the real pad name once even while the map is animating");
            w.strPad="LEFT"; expect(!nav.observe(game,35) && !nav.active,"confirm pad ignoring case");

            w.arrEvent=[]; w.strFrame="Enter"; w.strPad="Spawn";
            nav.begin(game,mark,"5",40); nav.observe(game,41);
            expect(jumps.length==2 && jumps[1]=="r1/Right/false" && !joins.length,"known cell jumps directly without an exit or a join");
            w.strFrame="r1"; w.strPad="Right"; pad.name="Right"; nav.observe(game,45);
            expect(!nav.active && !player.target && mobStops==1,"arrival without targeting, walking or restarting combat");
            wolf.dataLeaf.intHP=0;
            expect(!nav.begin(game,mark,"5",46) && !nav.active && jumps.length==2 && clicks==1,"dead or same-pad spawn completes without combat");
            pad.name="Right"; w.strPad="Left";
            nav.begin(game,mark,"5",47); nav.observe(game,48);
            expect(jumps.length==3 && jumps[2]=="r1/Right/false" && nav.active,"same cell uses a real spawn entrance at most once");
            w.strPad="Right"; nav.observe(game,49);
            w.monmap[0].strPad="monsterOnly";
            expect(!nav.begin(game,mark,"5",49) && !nav.active && jumps.length==3,"unusable spawn pad finishes at the cell without a timeout");
            w.monmap[0].strPad="Right"; pad.name="Left";
            expect(nav.begin(game,mark,"999",49)!=null && !nav.active,"removed spawn");
            w.strAreaName="other-2"; w.strFrame="Enter"; w.strPad="Spawn";
            expect(nav.begin(game,mark,"5",50)!=null && !nav.active,"stale mob list cannot join a map");
            w.strAreaName="fixture-5678"; nav.begin(game,mark,null,55); nav.observe(game,56);
            expect(joins.join()=="fixture-1234/r1/left" && nav.active,"different room number joins exactly once");
            w.strAreaName=mark.area;
            expect(nav.observe(game,60)!=null && !nav.active && jumps.length==3,"honor a redirected entry");
            w.arrEvent=[door]; door.enabled=false;
            expect(nav.begin(game,mark,"5",65)!=null && !nav.active && clicks==1 && joins.length==1,"unavailable cell never rejoins");
            door.enabled=true; door.visible=false;
            expect(nav.begin(game,mark,"5",66)!=null && clicks==1,"hidden control stays unavailable");
            door.visible=true; door.tMap="other";
            expect(nav.begin(game,mark,"5",67)!=null && clicks==1,"ignore an exit to another map");
            door.tMap=""; nav.begin(game,mark,"5",70);
            expect(nav.observe(game,4070)!=null && !nav.active && joins.length==1 && clicks==2,"blocked jump expires without retry");
            nav.begin(game,mark,"5",4080); nav.cancel(); w.strFrame="r1"; w.strPad="Right";
            expect(!nav.observe(game,4090) && !nav.active && mobStops==1,"ignore a cancelled arrival");

            w.strFrame="Enter"; w.strPad="Spawn"; nav.begin(game,mark,"5",5000);
            game.sfc.myUserName="Other"; player.objData.strUsername="Other"; nav.observe(game,5001);
            expect(!nav.active && mobStops==1,"stop on account switch");
            w.strAreaName="other-3"; nav.begin(game,mark,null,6000);
            w.strAreaName=mark.area; w.strFrame="r1"; w.strPad="Right"; w.map.currentLabel="r1";
            nav.observe(game,6001); var jumpCount:int=jumps.length; nav.observe(game,6002); nav.observe(game,6003);
            expect(jumps.length==jumpCount+1 && joins.length==2,"one pad correction after an instance join");
            w.strPad="Left"; nav.observe(game,6004); expect(!nav.active,"confirmed cross-instance bookmark");
            // A fresh instance, unvisited cells and duplicate names. No target,
            // exit, live monster, or player pad is required for a listed frame.
            w.strAreaName="pyramid-1"; w.strMapName="pyramid"; w.strFrame="Enter"; w.strPad="Spawn";
            w.map.currentLabels=[{name:"Enter"},{name:"r1"},{name:"r7"}];
            w.arrEvent=[]; w.monsters=[];
            w.monmap=[{MonMapID:13,MonID:3,strFrame:"r1"},{MonMapID:14,MonID:3,strFrame:"R7",strPad:"mon9"},
                {MonMapID:15,MonID:3,strFrame:"missing"}];
            var choice:Object={area:w.strAreaName,cell:"r1"};
            jumpCount=jumps.length;
            expect(!nav.begin(game,choice,"14",7000) && nav.active,"first visit accepted by spawn ID");
            expect(jumps.length==jumpCount+1 && jumps[jumpCount]=="r7/Left/false","real frame case, player pad only");
            w.strFrame="r7"; w.strPad="Left"; w.map.currentLabel="r7";
            expect(!nav.observe(game,7001) && !nav.active && !player.target && joins.length==2,"jump only inside this instance");
            expect(nav.begin(game,choice,"15",7002)!=null && jumps.length==jumpCount+1,"unlisted frame stays unavailable");
            expect(!nav.begin(game,choice,"13",7003) && jumps[jumpCount+1]=="r1/Left/false","unvisited spawn without a pad");
            expect(nav.observe(game,11003)!=null && !nav.active && jumps.length==jumpCount+2,"no retries or joins on rejection");
            // A portal to a different map can reuse the local cell name.
            door.tCell="r1"; door.tMap="elsewhere"; w.arrEvent=[door];
            expect(!nav.begin(game,choice,"13",11003) && jumps.length==jumpCount+3,"foreign exit cannot hide a valid local cell");
            // The destination has only a Right entrance. Center is not walkable.
            w.strFrame="r1"; w.map.currentLabel="r1"; w.strPad="Center"; pad.name="Right";
            nav.observe(game,11004); nav.observe(game,11005); nav.observe(game,11006);
            expect(nav.active && jumps.length==jumpCount+4 && jumps[jumpCount+3]=="r1/Right/false","correct center landing once using the loaded entrance");
            w.strPad="Right"; nav.observe(game,11007);
            expect(!nav.active,"finish only after the game confirms the entrance");
            door.tMap="";
            door.tCell="r7"; door.enabled=false; w.arrEvent=[door]; w.strFrame="Enter";
            expect(nav.begin(game,choice,"14",11004)!=null && jumps.length==jumpCount+4,"disabled exit overrides a remembered pad");

            w.mapLoadInProgress=true; expect(!nav.bookmark(game),"ignore incomplete map transitions");
        }

        private static function checkResourceRules():void {
            var self:Object = {dataLeaf:{intHP:70000,intHPMax:200000,intMP:80,intMPMax:200}};
            var target:Object = {dataLeaf:{intHP:1200000,intMP:0,hudAuras:{"Battle Focus":{n:3,end:0}}}};
            var ally:Object = {strFrame:"A",intHP:180,intHPMax:600};
            var world:Object = {myAvatar:self,strFrame:"A",partyMembers:["Me","AlLy","Away","Dead","Unseen"],
                uoTree:{me:{strFrame:"A",intHP:1},ally:ally,away:{strFrame:"B",intHP:1,intHPMax:100},
                    dead:{strFrame:"A",intHP:0,intHPMax:50},stranger:{strFrame:"A",intHP:1,intHPMax:100}}};
            var game:Object = {world:world,sfc:{myUserName:"Me"}};
            var step:Object = {slot:2,wait:true,match:"all",rules:[]};
            function condition(kind:String, who:String, op:String, unit:String, value:int):Object {
                return {kind:kind,who:who,op:op,unit:unit,value:value};
            }
            function expect(rule:Object, yes:Boolean, detail:String):void {
                step.rules=[rule];
                if (!SkillRules.valid([step]) || SkillRules.allows(step,game,target) != yes) throw new Error("Rule: "+detail);
            }
            var hp:Object=condition("hp","self","lte","percent",35);
            var mana:Object=condition("mp","self","gte","raw",80);
            var party:Object=condition("partyhp","party","lte","percent",30);
            expect(hp,true,"equal health percent"); self.dataLeaf.intHP++; expect(hp,false,"one point above threshold");
            expect(mana,true,"equal mana points"); mana.value=81; expect(mana,false,"mana below threshold");
            expect(condition("mp","self","gte","percent",40),true,"mana percent equality");
            expect(condition("hp","target","gte","raw",1200000),true,"large points without max");
            expect(condition("hp","target","gte","percent",1),false,"unknown max");
            expect(condition("mp","target","lte","raw",0),true,"zero is observed");
            delete target.dataLeaf.intMP; expect(condition("mp","target","lte","raw",0),false,"missing is not zero");
            expect(party,true,"equal party health");
            expect(condition("partyhp","party","gte","raw",180),true,"party points");
            ally.strFrame="B"; expect(party,false,"exclude self, outsider, dead and other rooms");
            ally.strFrame="A"; world.partyMembers=[]; expect(party,false,"empty party");
            var aura:Object={kind:"aura",who:"target",name:" battle FOCUS ",op:"lte",value:3};
            expect(aura,true,"named aura at most"); aura.op="gte"; expect(aura,true,"exact stacks");
            aura.value=4; expect(aura,false,"insufficient stacks");
            aura.name="Absent"; aura.op="lte"; aura.value=0; expect(aura,true,"observed zero stacks");
            delete target.dataLeaf.hudAuras; expect(aura,false,"no aura snapshot");
            self.dataLeaf.intHP=70000;
            expect({kind:"hp",who:"self",op:"below",value:35},false,"legacy less than stays strict");
            expect({kind:"mp",who:"self",op:"above",value:40},false,"legacy greater than stays strict");
            step.rules=[hp,mana]; step.match="any";
            if (!SkillRules.allows(step,game,target)) throw new Error("Rule: any");
            step.match="all"; if (SkillRules.allows(step,game,target)) throw new Error("Rule: all");
            step.rulesEnabled=false; if (!SkillRules.valid([step]) || !SkillRules.allows(step,game,target)) throw new Error("Rule: off");
            step.rulesEnabled=true; if (SkillRules.allows(step,game,target)) throw new Error("Rule: enabled again");
            step.rules=[condition("hp","self","lte","percent",101)]; if (SkillRules.valid([step])) throw new Error("Rule: invalid percent");
            step.rules=[condition("partyhp","target","lte","raw",1)]; if (SkillRules.valid([step])) throw new Error("Rule: invalid party subject");
        }

        // Read the attached client first. Exercise two distinct names and logout
        // with a local world so CI never changes an account or joins a server.
        public static function checkReader(live:CurrentMapReader, config:File, note:Function):void {
            var input:FileStream = new FileStream();
            input.open(config, FileMode.READ);
            var names:Array;
            try { names = JSON.parse(input.readUTFBytes(input.bytesAvailable)) as Array; }
            finally { input.close(); }
            if (!names || names.length != 2 || names[0] == names[1]) throw new Error("Invalid map test data.");
            live.read(function(initial:String, failure:String):void {
                if (failure != null) { note("MAP_ERROR " + failure); return; }
                note("MAP_LIVE " + JSON.stringify(initial));
                var fixture:Object = {world:{strMapName:names[0]}};
                var reader:CurrentMapReader = new CurrentMapReader(function():Object { return fixture; });
                var index:int = 0;
                function received(map:String, error:String):void {
                    if (error != null) { note("MAP_ERROR " + error); reader.dispose(); return; }
                    note("MAP_SAMPLE " + JSON.stringify(map));
                    ++index;
                    if (index == 3) { reader.dispose(); return; }
                    fixture.world = index == 1 ? {strMapName:names[1]} : null;
                    reader.read(received);
                }
                reader.read(received);
            });
        }

        public static function run(game:MovieClip):Object {
            if (game.stage.scaleMode != StageScaleMode.SHOW_ALL ||
                game.stage.stageWidth != 960 || game.stage.stageHeight != 550 ||
                game.stage.getChildAt(0) != game || game.x != 0 || game.y != 0 ||
                game.scaleX != 1 || game.scaleY != 1 || game.scrollRect != null) {
                throw new Error("The legacy game coordinate system changed.");
            }
            var worldClass:Class = ApplicationDomain.currentDomain.getDefinition("World") as Class;
            var previous:Object = worldClass["currentInstance"];
            var host:MovieClip = new MovieClip();
            host.visible = false;
            host["ui"] = null;
            host["litePreference"] = {data: {bSmoothBG: false}};
            host["chatF"] = {mute: {timer: new Timer(1000)}, unmuteMe: function(event:Object):void {}};
            game.addChild(host);
            var world:MovieClip;
            try {
                world = new worldClass(host) as MovieClip;
                host["world"] = world;
                host.addChild(world);
                var map:MovieClip = world["map"] as MovieClip;
                var ground:MovieClip = new MovieClip();
                ground.graphics.beginFill(0x39A8D8);
                ground.graphics.drawRect(0, 0, 960, 500);
                ground.graphics.endFill();
                ground.graphics.beginFill(0xE83E8C);
                ground.graphics.drawRect(0, 0, 30, 500);
                ground.graphics.endFill();
                map.addChild(ground);

                // Negative control: the transform used by 0.1.6 must fail.
                host.x = 64;
                host.scaleX = host.scaleY = 0.75;
                world["applySmoothBG"]();
                var broken:Bitmap = map.getChildByName("bmp0") as Bitmap;
                var chars:MovieClip = world["CHARS"] as MovieClip;
                var wrong:Point = chars.globalToLocal(new Point(400, 300));
                if (broken == null || broken.bitmapData.getPixel(10, 100) == 0xE83E8C ||
                    (Math.abs(wrong.x - 400) < 0.01 && Math.abs(wrong.y - 300) < 0.01)) {
                    throw new Error("The regression check did not detect the old transform.");
                }

                host.x = 0;
                host.scaleX = host.scaleY = 1;
                world["applySmoothBG"]();
                var restored:Bitmap = map.getChildByName("bmp0") as Bitmap;
                var target:Point = chars.globalToLocal(new Point(400, 300));
                if (restored == null || restored.bitmapData.getPixel(10, 100) != 0xE83E8C ||
                    Math.abs(target.x - 400) > 0.01 || Math.abs(target.y - 300) > 0.01) {
                    throw new Error("Map rasterisation or movement coordinates are incorrect.");
                }
                return {old_transform_detected: true, map_left_edge_restored: true,
                    movement_coordinates_restored: true};
            } finally {
                if (world != null) {
                    world["cleanupMap"]();
                    world["killTimers"]();
                    world["killListeners"]();
                }
                if (host.parent != null) host.parent.removeChild(host);
                worldClass["currentInstance"] = previous;
            }
            return null;
        }
    }
}

import flash.display.Sprite;

// A named entry object supplied by the map used in the direct-travel check.
internal final class Pad_1 extends Sprite {}

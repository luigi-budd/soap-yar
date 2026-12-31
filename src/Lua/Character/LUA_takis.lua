-- same as soap.lua lol, mostly recycled code from
-- the old takis version and soap's code.
-- they both function mostly the same and have most of the same systems,
-- so itd make sense for them to behave similarly too

local CV = SOAP_CV

local Event_CharOnDamage = Takis_Hook.events["Char_OnDamage"]
local Event_CharOnDeath = Takis_Hook.events["Char_OnDeath"]

local TAKIS_WDIVEVFX = TR - 1

local armacolors = {
	SKINCOLOR_KETCHUP, SKINCOLOR_PEPPER, SKINCOLOR_CRIMSON, SKINCOLOR_GARNET, SKINCOLOR_VOLCANIC
}

local function dust_type(me)
	return (me.eflags & (MFE_UNDERWATER|MFE_TOUCHWATER)) and P_RandomRange(MT_SMALLBUBBLE,MT_MEDIUMBUBBLE) or MT_SOAP_DUST
end
local function dust_noviewmobj(dust)
	dust.dontdrawforviewmobj = me
end
local function stupidbouncesectors(mobj, sector)
    for fof in sector.ffloors()
        if not (fof.fofflags & FOF_BOUNCY) and (GetSecSpecial(fof.master.frontsector.special, 1) != 15)
            continue
        end
        if not (fof.fofflags & FOF_EXISTS)
            continue
        end
        if (mobj.z+mobj.height+mobj.momz < fof.bottomheight) or (mobj.z-mobj.momz > fof.topheight)
            continue
        end
        return true
    end
end

local function do_jump_effect(p,me,soap)
	Soap_DustRing(me,
		dust_type(me), 8,
		{me.x,me.y,me.z},
		me.radius / 2,
		8*me.scale,
		me.scale * 3/2,
		me.scale / 2,
		false,
		dust_noviewmobj
	)
	
	Soap_SquashMacro(p, {ease_func = "outsine", ease_time = 8, x = -FU*7/10, y = -FU/2, name = "jumpeffect"})
	Soap_RemoveSquash(p, "soap_slide")
	Soap_RemoveSquash(p, "landeffect")
	Soap_RemoveSquash(p, "Takis_Clutch")
	me.soap_jumpdust = 4
	me.soap_jumpeffect = nil
end

local function P_PitchRoll(me, frac)
	me.eflags = $|MFE_NOPITCHROLLEASING
	local angle = R_PointToAngle2(0,0, me.momx,me.momy)
	local mang = R_PointToAngle2(0,0, FixedHypot(me.momx, me.momy), me.momz)
	mang = InvAngle($)
	
	local destpitch = FixedMul(mang, cos(angle))
	local destroll = FixedMul(mang, sin(angle))
	me.pitch = P_Lerp(frac, $, destpitch)
	me.roll  = P_Lerp(frac, $, destroll)
end

local function dolunge(p,me,soap, fromjump)
	Soap_DoLunge(p, fromjump)
end

local accelerative_speedlines = Soap_AccelerativeSpeedlines

local function canslingshot(p, takis)
	local lenient = 8 + p.cmd.latency
	
	--clutch spin
	if ( ((takis.clutch.combo >= 1)
	and (takis.clutch.good >= TR - lenient))
	--or we just clutched but didnt spam
	or (takis.clutch.tics >= (23 - lenient) and takis.clutch.good >= 0 and takis.clutch.time >= (lenient - p.cmd.latency)) )
	--feels nice
	or takis.clutch.spin
		return true
	end
	return false
end

local function generic_slingshot(p,me,takis, stop_ang)
	local didit = false
	if canslingshot(p, takis)
		P_Thrust(me,R_PointToAngle2(0,0,me.momx,me.momy),10*me.scale)
		
		for i = 0,9
			Soap_WindLines(me)
		end
		
		if not (p.pflags & PF_SPINNING or p.inkart)
			takis.bashspin = TR/2
			takis.clutch.spin = TR*3/4 + p.cmd.latency
		end
		
		--S_StartSound(me,sfx_sp_top)
		me.state = S_PLAY_TAKIS_TORNADO
		
		--reset clutch timer
		takis.clutch.combo = $ + 1
		takis.clutch.time = CLUTCH_TICS
		takis.clutch.spamtime = CLUTCH_TICS
		takis.clutch.misfire = CLUTCH_MISFIRE
		takis.frictionfreeze = $ + TR/2
		takis.clutch.slinglag = true
		takis.dived = false
		
		Soap_SquashMacro(p, {
			ease_func = "inexpo",
			ease_time = 6,
			x = -FU * 3/5,
			y = -FU/3,
			singular = true,
			name = "soap_ramsquish"
		})
		
		if not (takis.fx.dash_aura and takis.fx.dash_aura.valid)
			local follow = P_SpawnMobjFromMobj(me,0,0,0,MT_SOAP_FREEZEGFX)
			follow.tics = -1
			follow.fuse = -1
			follow.tracer = me
			follow.bigwind = true
			follow.state = S_TAKIS_SLINGFX
			follow.dontdrawforviewmobj = me
			follow.zcorrect = true
			follow.angle = me.angle - ANGLE_90
			follow.firstangle = follow.angle
			follow.spritexscale = $ * 3/2
			follow.spriteyscale = follow.spritexscale
			follow.dist = 20*FU
		end
		didit = true
	else 
		takis.afterimaging = false
		/*
		stopmom(takis,me,
			stop_ang ~= nil and stop_ang or TakisMomAngle(me)
		)
		*/
	end
	return didit
end

local function playknockout_kbsfx(p,me,soap)
	local speed = FixedMul(soap.accspeed, me.scale)
	if me.soap_damagevar
		speed = max($, me.soap_damagevar.threshold)
		speed = max($, FixedHypot(me.soap_damagevar.speed, me.soap_damagevar.momz / 4))
	end
	if (SOAP_DEBUG and SOAP_DEBUG & DEBUG_KNOCKBACK)
		printf(
			"%s is playing knockback sound (%d)\n"..
			"\tplayerspeed: %f\n"..
			"\tthreshold:   %f\n"..
			"\tworkspeed:   %f\n",
			
			p.name, leveltime,
			soap.accspeed,
			me.soap_damagevar.threshold,
			speed
		)
	end
	if speed <= 15 * me.scale then return end
	
	local sound = sfx_sp_kb0 + clamp(0,
		FixedMul(2*FU, FixedDiv(speed - 30*FU, 10*FU)),
		2*FU
	)/FU
	S_StartSound(me, sound)
	S_StartSound(me, sound)
end

local function playknockoutsfx(p,me,soap)
	if not me.health then return end
	
	if abs(leveltime - soap.kotic) < TR*3/2 then return end
	soap.kotic = leveltime
	
	local chance = true
	local closesound = P_RandomChance(FU/50) and sfx_sp_em1 or P_RandomRange(sfx_sp_ow0,sfx_sp_ow1)
	local farsound = P_RandomRange(sfx_sp_ow2, sfx_sp_ow5)
	local sound = closesound
	local farchance = P_RandomChance(FU*3/4)
	
	if R_PointToDist(me.x,me.y) >= 1024*FU * 4
	and farchance
	and (p ~= displayplayer)
		sound = farsound
	end
	if Soap_IsCompGamemode()
		chance = P_RandomChance(FU/10)
		S_StartSoundAtVolume(me, sfx_s3k61, 255 * 3/4)
	end
	if not chance then return end
	
	S_StartSound(me,sound)
end
local function doknockback(p,me,soap)
	me.state = S_PLAY_SOAP_KNOCKOUTDOLL
end
local function handle_knockback(p,me,soap)
	P_Thrust(me, me.soap_damagevar.ang, me.soap_damagevar.speed)
	if me.soap_damagevar.momz
		P_SetObjectMomZ(me, me.soap_damagevar.momz / 4)
	end
	playknockout_kbsfx(p,me,soap)
	local kb_speed = FixedHypot(me.soap_damagevar.speed, me.soap_damagevar.momz / 4)
	if max(me.soap_damagevar.threshold, kb_speed) >= 30*me.scale
		playknockoutsfx(p,me,soap)
		
		P_MovePlayer(p)
		me.state = S_PLAY_SOAP_KNOCKOUTDOLL
		
		local s = P_SpawnMobjFromMobj(me,
			0,0,FixedDiv(me.height,me.scale) / 2, MT_SOAP_WALLBUMP
		)
		s.frame = 36|FF_PAPERSPRITE|FF_FULLBRIGHT
		s.angle = me.soap_damagevar.ang + ANGLE_90
		if (me.soap_inf and me.soap_inf.valid)
		and me.soap_inf.color ~= SKINCOLOR_NONE
			s.color = me.soap_inf.color
		else
			s.color = SKINCOLOR_WHITE
		end
		s.blendmode = AST_ADD
		
		s.tics = 16
		s.fuse = 16
		s.fusefade = 6
		s.flags = $|MF_NOGRAVITY
		
		s.scale = $ / 4
		s.destscale = me.scale * 5
		s.scalespeed = FixedDiv(s.destscale - s.scale, s.tics*FU)
	end
	
	if (SOAP_DEBUG and SOAP_DEBUG & DEBUG_KNOCKBACK)
		printf(
			"%s carried out knockback (%d)\n"..
			"\tplayerspeed: %f",
			
			p.name, leveltime,
			R_PointTo3DDist(0,0,0, me.momx,me.momy,me.momz)
		)
	end
	
	me.soap_kbvfx = 0
	me.soap_damagevar = nil
end

local NINJA_FRONT = 1<<0
local NINJA_FLAME = 1<<1
local NINJA_RING  = 1<<2

local NINJA_HANGOFF = 36*FU
local NINJA_VANGOFF = 20*FU
local function ninjabelt_vfx(p,me,soap, type, alt)
	local angle,vertang = R_PointTo3DAngles(0,0,0, me.momx,me.momy,me.momz)
	if FixedHypot(FixedHypot(me.momx, me.momy), me.momz) <= me.scale
		angle = me.angle
	end
	local frontpush = FixedDiv(me.radius,me.scale) * 2
	local sidepush = Soap_RandomFixedRange(-frontpush/3, frontpush/3)
	local toppush = FixedDiv(me.height,me.scale) / 2 + Soap_RandomFixedRange(-frontpush / 3, frontpush / 3)
	local s
	
	if (type & NINJA_FRONT)
		s = P_SpawnMobjFromMobj(me,
			P_ReturnThrustX(nil, angle, frontpush) + P_ReturnThrustX(nil, angle+ANGLE_90, sidepush),
			P_ReturnThrustY(nil, angle, frontpush) + P_ReturnThrustY(nil, angle+ANGLE_90, sidepush),
			toppush + FixedMul(sin(vertang), toppush), MT_PARTICLE
		)
		s.scale = FixedMul($ / 2, FU + Soap_RandomFixedRange(-FU/3,FU/3))
		s.state = S_SOAP_IMPACT_LINE2F
		local h,v = R_PointTo3DAngles(
			s.x,s.y,s.z,
			me.x+P_ReturnThrustX(nil, angle, frontpush*3/2),me.y+P_ReturnThrustY(nil, angle, frontpush*3/2),me.z + me.height/2
		)
		s.angle = h + ANGLE_180
		s.rollangle = v + InvAngle(vertang)
		s.color = armacolors[P_RandomRange(1,#armacolors)]
		local offset = P_RandomRange(0, 2)
		s.anim_duration = $ + offset
		s.tics = $ + offset
		s.momx = $ + me.momx
		s.momy = $ + me.momy
		s.momz = $ + me.momz
		s.dontdrawforviewmobj = me
		
		if not CV.rotations.value
			s.flags2 = $|MF2_DONTDRAW
		end
	end
	
	if (type & NINJA_FLAME)
	and (leveltime % 2 == 0 or (alt ~= nil))
		s = P_SpawnMobjFromMobj(me,
			P_RandomRange(-16,16)*FU,
			P_RandomRange(-16,16)*FU,
			P_RandomRange(-8,32)*FU,
			MT_SOAP_FREEZEGFX
		)
		s.state = mobjinfo[MT_FLAMEPARTICLE].spawnstate
		s.tracer = me
		s.nofxadjust = true
		s.ninjadive = true
		s.spritexscale = Soap_RandomFixedRange($/2, $*3/2)
		if alt
			s.spritexscale = $ * 2
		end
		s.spriteyscale = s.spritexscale
		
		s.drawonlyforplayer = p
		s.dontdrawforviewmobj = me
		s.renderflags = $|RF_FULLBRIGHT
		--s.blendmode = AST_ADD
		
		-- honestly im not sure how netsafe
		-- it is to have one of these vectors
		-- in a mobj
		s.anchor = Vec3.New(
			me.x,me.y,me.z
		)
		s.offset = Vec3.MobjPosToVec(s) - s.anchor
		
		s.offsetmom = Vec3.New(0,0,0)
		s.offsetparentmom = Vec3.MobjMomToVec(me)
		s.offsetspeed = Soap_RandomFixedRange(5*me.scale, 16*me.scale)
		s.movefactor = P_RandomRange(FU*7/8, FU*98/100)
		s.angles = {
			h = FixedAngle(360*P_RandomFixed()),
			hc = Soap_RandomFixedRange(-18*FU, 18*FU),
			v = FixedAngle(Soap_RandomFixedRange(-180*FU, 180*FU)),
			vc = Soap_RandomFixedRange(-20*FU, 20*FU),
		}
		s.fadeat = P_RandomRange(6,10)
	end
	
	if (leveltime % 6 == 0 or (alt ~= nil))
	and (type & NINJA_RING)
		if alt ~= nil
			angle = alt
		end
		
		s = P_SpawnMobjFromMobj(me,
			0,0,FixedDiv(me.height,me.scale) / 2, MT_SOAP_WALLBUMP
		)
		s.state = S_TAKIS_NBR_B
		s.angle = angle + ANGLE_90
		s.color = SKINCOLOR_KETCHUP
		s.blendmode = (alt == nil) and AST_ADD or AST_TRANSLUCENT
		s.flags = $|MF_NOGRAVITY
		
		s.tics = (alt ~= nil) and 40 or 18
		s.fuse = s.tics
		s.nothink = true
		s.rollangle = FixedAngle(45*P_RandomRange(0,7)*FU)
		if not CV.rotations.value
			-- should be fine since random was already called
			s.rollangle = 0
		end
		s.random = FixedAngle(15*FU)
		
		if alt ~= nil
			s.scale = $ * 2
			s.fusefade = 6
		else
			s.alpha = FU * 5/6
		end
		s.destscale = 0
		s.scalespeed = FixedDiv(s.scale, s.tics*FU)
		
		s.momx = $ + me.momx / 5
		s.momy = $ + me.momy / 5
		s.momz = $ + me.momz / 5
		
		-- toplayerrrrrrrr
		local b = P_SpawnMobjFromMobj(me,
			0,0,FixedDiv(me.height,me.scale) / 2, MT_SOAP_WALLBUMP
		)
		b.state = S_TAKIS_NBR_T
		b.angle = s.angle
		b.color = s.color
		b.blendmode = s.blendmode
		b.flags = $|MF_NOGRAVITY
		
		b.tics, b.fuse, b.nothink = s.tics, s.fuse, s.nothink
		b.rollangle = -s.rollangle
		b.random = -s.random
		
		b.scale = s.scale
		b.destscale, b.scalespeed = s.destscale, s.scalespeed
		b.fusefade = s.fusefade
		
		b.momx, b.momy, b.momz = s.momx, s.momy, s.momz
		b.dispoffset = 10
		b.alpha = s.alpha
	end
end

local function hammerblast_thinker(p,me,takis)
	local hammer = takis.hammer
	
	if not me.health
		Takis_ResetHammerTime(p)
		takis.accspeed = 0
		return
	end
	
	if (me.flags & MF_NOTHINK)
		Takis_ResetHammerTime(p)
		takis.accspeed = 0
		me.momx,me.momy,me.momz = 0,0,0
		return
	end
	
	p.charflags = $ &~SF_RUNONWATER
	p.powers[pw_strong] = $|(STR_SPRING|STR_HEAVY|STR_SPIKE)
	takis.noability = $|NOABIL_HAMMER
	--control better
	takis.setrolltrol = true
	p.thrustfactor = skins[TAKIS_SKIN].thrustfactor*3/2
	p.drawangle = me.angle
	
	if (p.pflags & PF_SHIELDABILITY)
		p.pflags = $ &~PF_SHIELDABILITY
	end
	
	--right side up lol
	me.pitch = FixedMul($,FU*3/4)
	me.roll = FixedMul($,FU*3/4)
	
	if me.state ~= S_PLAY_MELEE
	and not (takis.inPain or me.state == S_PLAY_TAKIS_HSTART)
		me.state = S_PLAY_MELEE
	end
	
	hammer.jumped = 0
	if hammer.down == 1
		Soap_ZLaunch(me,12*FU)
		hammer.wentdown = false
	end
	
	takis.dived = true
	if takis.in2D
		p.drawangle = hammer.angle
	end
	me.momz = $+P_GetMobjGravity(me)
	
	local dontdostuff = false
	
	--the main stuff
	local fallingspeed = (8*me.scale)
	if (takis.inWater) then fallingspeed = $*3/4 end
	
	if me.momz*takis.gravflip <= fallingspeed
	or hammer.wentdown == true
		--me.momz = $*15/8
		me.momz = $-((me.scale*11/10)*takis.gravflip)
		if p.powers[pw_shield] & SH_FORCE
			me.momz = $+P_GetMobjGravity(me)
		end
		
		hammer.wentdown = true
		
		if not S_SoundPlaying(me,sfx_tk_hmd)
			S_StartSoundAtVolume(me,sfx_tk_hmd,255*7/10)
		end
		
		/*
		if hammer.down
		and (hammer.down % 5 == 0)
		and (me.momz*takis.gravflip <= 16*me.scale)
			P_SpawnGhostMobj(me)
		end
		*/
		dontdostuff = Takis_HammerBlastHitbox(p)
	end
	
	local superspeed = -60*me.scale
	if (me.momz*takis.gravflip <= superspeed + 5*me.scale)
	and not (takis.last.momz*takis.gravflip <= superspeed + 5*me.scale)
		S_StartSound(me,sfx_tk_fst)
	end
	
	hammer.down = $+1
	
	local domoves = true
	--cancel conds.
	if not (takis.notCarried)
		hammer.down = 0
		domoves = false
	elseif (me.eflags & MFE_SPRUNG
	or takis.fakesprung)
		hammer.down = 0
		me.state = S_PLAY_SPRING
		Soap_ResetState(p)
		
		p.pflags = $ &~(PF_JUMPED|PF_THOKKED)
		takis.dived = false
		domoves = false
	elseif not me.health
	or (takis.inPain)
	or not (takis.notCarried)
		hammer.down = 0
		domoves = false
	elseif dontdostuff
		hammer.down = 0
		domoves = false				
	end
	if not domoves
		Takis_ResetHammerTime(p)
		return
	end
	if abs(me.momz) <= me.scale * 3/2
		hammer.stuck = $ + 1
		if hammer.stuck >= 2*TR
			Takis_ResetHammerTime(p)
			me.state = S_PLAY_FALL
			return
		end
	end
	
	--hit ground
	if (takis.onGround or P_CheckDeathPitCollide(me))
	or (Soap_BouncyCheck(p))
		Takis_DoHammerBlastLand(p,domoves)
	end
end

Takis_Hook.addHook("PreThinkFrame",function(p)
	local me = p.realmo
	if (me.skin ~= TAKIS_SKIN) then return end
	local takis = p.soaptable
	
	if (p.powers[pw_carry] == CR_NIGHTSMODE)
	and takis.use == 1
		if Takis_DoClutch(p)
			p.cmd.buttons = $ &~BT_USE
		end
	end
end)

Takis_Hook.addHook("Takis_Thinker",function(p)
	local me = p.realmo
	local soap = p.soaptable
	
	local squishme = true
	local clutch = soap.clutch
	local hammer = soap.hammer
	local washammering = hammer.down
	local wasafterimaging = soap.afterimage
	soap.afterimage = false
	p.powers[pw_strong] = $ &~(STR_SPIKE)
	me.soap_supervfx = soap.doSuperBuffs
	
	--TODO: move this skid block somewhere else?
	if (p.skidtime)
	and (me.state == S_PLAY_SKID)
		if soap.skidframe == -1
			if wasafterimaging
				soap.skidframe = B
			else
				soap.skidframe = A
			end
		end
		me.frame = ($ &~FF_FRAMEMASK)|soap.skidframe
		
		if soap.skidframe == B
		and (leveltime % 4 == 0)
			local sp = P_SpawnMobjFromMobj(me,0,0,0,MT_SOAP_SPARK)
			sp.color = SKINCOLOR_ORANGE
			sp.adjust_angle = p.drawangle + FixedAngle(Soap_RandomFixedRange(-60*FU, 60*FU))
			sp.angle = sp.adjust_angle
			sp.target = me
			
			sp.spritexscale = FU / 2
			sp.spriteyscale = FU / 2
		end
	else
		soap.skidframe = -1
		S_StopSoundByID(me,skins[TAKIS_SKIN].soundsid[SKSSKID])
	end
	
	--momentum speedslop msv6
	do
		local topspeed = p.normalspeed
		if (me.state == S_PLAY_RUN)
			topspeed = p.runspeed - 2*FU
		end
		
		if (p.cmd.forwardmove or p.cmd.sidemove)
		and soap.accspeed >= topspeed
		and me.friction < FU
		and not (p.pflags & PF_SPINNING)
		and not (p.charability == CA_NONE and p.charability2 == CA2_NONE)
			me.friction = FU - FU/50
		end
		
		if me.friction > ORIG_FRICTION
		and not (p.spectator or p.pflags & PF_SPINNING)
		and not (p.charability == CA_NONE and p.charability2 == CA2_NONE)
			if (soap.frictionfreeze == 0)
				local offset = soap.accspeed - topspeed
				
				--staying at slightly above top speed
				if (offset <= FU*3/2)
					soap.frictionremove = $ + 1
					if soap.frictionremove >= TR/2
						me.friction = ORIG_FRICTION
					end
				else
					soap.frictionremove = 0
				end
				
			else
				soap.frictionfreeze = $-1
				if soap.accspeed >= 60*FU
					soap.frictionfreeze = $/2
				end
				soap.frictionfreeze = max($,0)
				soap.frictionremove = 0
				me.friction = FU
			end
		else
			soap.frictionfreeze = 0
			soap.frictionremove = 0
		end
		
		if not soap.noairdrag
			local airdragcap = (p.powers[pw_shield] & SH_NOSTACK == SH_WHIRLWIND) and TAKIS_AIRDRAGCAPWHIRL or TAKIS_AIRDRAGCAP
			
			if not soap.onGround
			and soap.accspeed >= airdragcap
			and not (me.soap_tumble)
				local newspeed = soap.accspeed - FixedMul(soap.accspeed - airdragcap, TAKIS_AIRDRAGFRAC)
				me.momx = FixedMul(FixedDiv(me.momx,soap.accspeed), newspeed)
				me.momy = FixedMul(FixedDiv(me.momy,soap.accspeed), newspeed)
			end
		else
			soap.noairdrag = $ - 1
		end
	end
	
	--clutch timers
	do
		if (soap.accspeed <= 9*FU
		or (p.playerstate ~= PST_LIVE)
		or (soap.inPain))
		and not clutch.grace
		--or (takis.pitanim)
			clutch.tics = 0
			clutch.time = 0
			clutch.combo = 0
			clutch.misfire = 0
		end
		/*
		if (p.pflags & PF_SPINNING)
		or (me.state == S_PLAY_SOAP_SLIP)
			clutch.misfire = 0
			clutch.tics = 0
			clutch.time = 0
		end
		*/
		
		if clutch.good > 0
			clutch.good = max($ - 1, 0)
		--spammed
		elseif clutch.good < 0
			clutch.good = min($ + 1, 0)
		end
		clutch.spin = max($ - 1,0)
		
		if clutch.tics > 0
			clutch.tics = $ - 1
		elseif clutch.time == 0
		and not (hammer.down or clutch.grace)
			clutch.combo = 0
		end
		clutch.time = max($,0)
		clutch.grace = max($ - 1, 0)
		clutch.goodanim = max($ - 1, 0)
		
		if clutch.spamtime
			clutch.spamtime = $ - 1
		else
			clutch.spamcount = 0
		end
		
		if clutch.misfire
			if (soap.onGround)
			or p.powers[pw_carry] == CR_ROLLOUT
				if (p.panim == PA_DASH)
					clutch.misfire = $-1
					if clutch.misfire <= 0
						S_StartSoundAtVolume(me, sfx_tk_cl4, 255*4/5)
						clutch.time = 0
						me.state = S_PLAY_WALK
						Soap_ResetState(p)
					end
				else
					clutch.misfire = TR
				end
			else
				clutch.misfire = TR
			end
		end
		
		if clutch.slinglag
			S_StartSoundAtVolume(me, sfx_sp_top, 255 * 4/5)
			clutch.slinglag = false
		end

		if clutch.nights
			if (me.state ~= S_PLAY_TAKIS_TORNADO)
				me.state = S_PLAY_TAKIS_TORNADO
			end
			--other way
			if (p.flyangle > 90)
			and (p.flyangle < 270)
				me.rollangle = $ + ANGLE_90
			else
				me.rollangle = $ - ANGLE_90
			end
			if p.flyangle == 90
				me.rollangle = 0
			elseif p.flyangle == 270
				me.rollangle = ANGLE_180
			end
			
			clutch.nights = $ - 1
		end
	end
	
	--spin specials
	if (soap.use)
		
		--clutch
		local clutchlen = soap.onGround or p.powers[pw_carry] == CR_ROLLOUT
		local lenient = false
		if abs(me.z - me.floorz) <= 22 * me.scale
		and (soap.notCarried and (not p.boat))
		-- not if we just left the floor this tic
		and not (soap.jump_R or (me.eflags & MFE_GOOWATER) or soap.last.onground)
			clutchlen = true
			lenient = true
		end
		
		if (soap.use == 1)
		and (clutchlen)
		--and not soap.taunttime
		and me.health
		and (me.state ~= S_PLAY_GASP)
		and (me.sprite2 ~= SPR2_PAIN)
		and (p.powers[pw_carry] ~= CR_NIGHTSMODE)
		and not (soap.noability & NOABIL_CLUTCH)
		and not (soap.isSliding)
			if lenient
				P_SetObjectMomZ(me,-10*FU)
			end
			Takis_DoClutch(p)
		end
		
		--hammer blast
		if soap.use == (TR/5)
		and not soap.onGround
		and not hammer.down
		and not (soap.inPain)
		and me.health
		and (soap.notCarried)
		and not (soap.noability & NOABIL_HAMMER or hammer.lockout ~= 0)
			p.pflags = $|PF_THOKKED &~PF_SHIELDABILITY
			
			hammer.stuck = 0
			hammer.down = 1
			hammer.angle = p.drawangle
			S_StartSoundAtVolume(me,sfx_tk_ahm, 255*9/10)
			Soap_ZLaunch(me,
				10*skins["takisthefox"].jumpfactor
			)
			
			me.state = S_PLAY_TAKIS_HSTART
			Soap_SquashMacro(p, {
				ease_func = "inquad",
				ease_time = 10,
				x = -FU * 1/5,
				y = -FU/4,
			})
			--P_SetObjectMomZ(me,-9*FU)
		end
	end
	
	--c1 specials
	if (soap.c1)
		
		--dive
		if soap.c1 == 1
		and not (soap.dived)
		and (soap.notCarried)
		and me.state ~= S_PLAY_PAIN
		and me.health
		and not hammer.down
		--and not PSO
		and not (soap.noability & NOABIL_DIVE)
		and not (soap.inPain)
			hammer.jumped = 0
			soap.bashspin = 0
			
			local ang = Soap_ControlDir(p)
			if soap.io.airdashmode == "inputs"
				ang = Soap_ControlDir(p)
				--im not sure if this actually does anything
				--but it seems to work so im leaving it
				if ((me.flags2 & MF2_TWOD)
				or (twodlevel))
					if (p.cmd.sidemove > 0)
						ang = p.drawangle
					elseif (p.cmd.sidemove < 0)
						ang = InvAngle(p.drawangle)
					end
				end
			else
				ang = me.angle
			end
			S_StartSound(me,soap.inWater and sfx_splash or sfx_tk_div)
			
			local speed = soap.accspeed
			if soap.accspeed < 20*FU
				speed = 20*FU
			end
			if (p.powers[pw_shield] & SH_NOSTACK == SH_FLAMEAURA)
				if soap.accspeed < 42*FU
					speed = 42*FU
				elseif soap.accspeed <= 60*FU
					speed = $ + 12*FU
				end
				S_StartSoundAtVolume(me,sfx_s3k43, 255 / 2)
				--S_StartSoundAtVolume(me,sfx_sp_df1, 255 / 4)
				S_StartSoundAtVolume(me,sfx_tk_fdv, 255 / 2)
				
				for i = 0,10
					ninjabelt_vfx(p,me,soap, NINJA_FLAME, true)
				end
				ninjabelt_vfx(p,me,soap, NINJA_RING, ang)
				
				p.pflags = $|PF_SHIELDABILITY
			end
			P_InstaThrust(me,ang,FixedMul(speed,me.scale))
			
			local momz = FixedDiv(me.momz,me.scale)*soap.gravflip
			local thrust = min((momz * 3/5) + 8*FU, 20*FU)
			if (me.momz*soap.gravflip < 0)
				me.momz = -($ / 2)
			end
			Soap_ZLaunch(me,thrust * 3/2)
			
			p.drawangle = ang
			local vertang = R_PointToAngle2(0, 0, FixedHypot(me.momx, me.momy), me.momz)
			Soap_DustRing(me, dust_type(me), 16, {me.x,me.y,me.z + me.height/2},
				100*me.scale, 16*me.scale,
				me.scale/2, me.scale,
				true, function(s)
					s.momx = $ + me.momx * 3/4
					s.momy = $ + me.momy * 3/4
					s.momz = $ + me.momz * 3/4
					dust_noviewmobj(s)
					if (p.powers[pw_shield] & SH_NOSTACK == SH_FLAMEAURA)
					and s.type == MT_SOAP_DUST
						s.state = mobjinfo[MT_SMOKE].spawnstate
					end
				end,
				ang, vertang
			)
			if CV.rotations.value
				local sidepush = FixedDiv(me.radius,me.scale) * 3/2
				local toppush = FixedDiv(FixedDiv(me.radius,me.scale) * 3/2, 8*FU)
				local angstep = FixedDiv(45*FU, 8*FU)
				for i = -8, 8, 2
					if not i then continue end
					local s = P_SpawnMobjFromMobj(me,
						P_ReturnThrustX(nil, ang + ANGLE_90, sidepush * sign(i)),
						P_ReturnThrustY(nil, ang + ANGLE_90, sidepush * sign(i)),
						toppush * abs(i), MT_PARTICLE
					)
					s.scale = $ / 2
					s.state = S_SOAP_IMPACT_LINE
					s.angle = ang - ANG15 * sign(i) + ANGLE_180
					s.rollangle = InvAngle(vertang) + FixedAngle(angstep * abs(i)) - ANGLE_22h
					s.translation = "AllWhite"
					s.tracer = inf
					s.renderflags = $|RF_ALWAYSONTOP
					s.momx = $ + me.momx / 2
					s.momy = $ + me.momy / 2
					s.momz = $ + me.momz / 2
				end
			end
			Soap_SquashMacro(p, {ease_func = "outsine", ease_time = 12, x = FU*7/10, y = FU*3/10})
			Soap_RemoveSquash(p, "jumpeffect")
			
			p.pflags = $|PF_JUMPED|PF_THOKKED|PF_JUMPDOWN &~(PF_SPINNING)
			soap.dived = true
			soap.sprung = false
			soap.noability = $|NOABIL_SLIDE
			
			soap.noairdrag = min($ + TR / 2, TR)
			
			-- for ninja belt
			p.rmomx = me.momx - p.cmomx
			p.rmomy = me.momy - p.cmomy
			soap.onGround = false
			
			soap.swimmode = (soap.c2 and soap.inWater)
			if soap.swimmode
				S_StartSound(me, sfx_sp_cln)
			end
			
			me.state = S_PLAY_GLIDE
		end
		
	end
	
	-- pee poo
	-- first ever bloat-specific ability
	if not soap.inWater
	or not me.health
	or (me.state ~= S_PLAY_GLIDE) 
		if not soap.inWater and soap.swimmode
			me.momx = $ * 8/5
			me.momy = $ * 8/5
			me.momz = $ * 8/5
			S_StartSound(me, sfx_sp_cln)
			
			for i = 0,8
				Soap_WindLines(me,nil,nil,nil, i < 4 and 1 or -1)
			end
			me.soap_wasinswim = true
		end
		soap.swimmode = false
	end
	if soap.inWater and not soap.swimmode
	and me.state == S_PLAY_GLIDE
		if me.soap_wasinswim
			soap.swimmode = true
			me.soap_wasinswim = nil
		end
	end
	if soap.onGround
		me.soap_wasinswim = nil
	end
	if soap.swimmode
		local xyfrac = FU * 99 / 100
		if not (p.cmd.sidemove and p.cmd.forwardmove)
			xyfrac = FU * 98 / 100
		end
		local zfrac = FU * 95 / 100
		me.momx = FixedMul($, xyfrac)
		me.momy = FixedMul($, xyfrac)
		me.momz = FixedMul($, zfrac)
		me.momz = $ + FixedMul(FixedMul(FixedMul(FU / 2, clamp(0,FixedDiv(p.cmd.forwardmove*FU,35*FU),FU)), me.scale), sin(p.aiming))
		if (leveltime % 2 == 0)
		and (p.powers[pw_underwater] > 10*TR + 1)
			p.powers[pw_underwater] = $ + 1
		end
		
		if soap.jump == 1
		and not me.soap_waterfx
			P_SetObjectMomZ(me, 8*FU, true)
			me.soap_waterfx = 13
			S_StartSound(me, sfx_splash)
		end
		if me.soap_waterfx
			local frac = FU - ((FU/13)*me.soap_waterfx)
			local angle = 10*FU + ease.outquad(frac, 0, 100*FU)
			local rad = FixedDiv(me.radius * 2, me.scale)
			local z = FixedDiv(me.scale / 2, me.scale)
			for i = -1, 1, 2
				local a = p.drawangle + FixedAngle(angle * i)
				local b = P_SpawnMobjFromMobj(me,
					P_ReturnThrustX(nil, a, rad),
					P_ReturnThrustY(nil, a, rad),
					z, dust_type(me)
				)
				b.momx = $ + me.momx * 3/4
				b.momy = $ + me.momy * 3/4
				b.momz = $ + me.momz * 3/4
				b.fuse = 20
			end
			
			me.soap_waterfx = $ - 1
		end
		
		if soap.c1 == 1
		and not (soap.noability & NOABIL_SLIDE)
		and not me.soap_watercd
		and not me.soap_waterfx
			S_StartSound(me, sfx_sp_cln)
			soap.divewhirl = TAKIS_WDIVEVFX
			me.soap_watercd = TAKIS_WDIVEVFX
			
			me.momz = $ * 4/7
			P_3DThrust(me, Soap_ControlDir(p),p.aiming, 12*me.scale)
		end
		if me.soap_watercd
			me.soap_watercd = $ - 1
		end
	end
	
	-- c2 specials
	if (soap.c2)
		
		--slide
		-- soap's slide is just a better coded takis slide
		-- so we'll be using his code
		if (soap.c2 == 1 or (me.eflags & MFE_JUSTHITFLOOR))
		and soap.c3 == 0
		--and soap.taunttime == 0
		and me.health
			
			if soap.onGround
			and (me.state ~= S_PLAY_SOAP_SLIP)
			--and not ((takis.tauntmenu.open) and (takis.tossflag))
			and not (soap.isSliding)
			and not (soap.noability & NOABIL_SLIDE)
			and soap.notCarried
				--if you were spinning already, and WERENT sliding,
				--you can flop on your belly so you can lunge later
				local wasspinning = (p.pflags & PF_SPINNING)
				
				local ang = R_PointToAngle2(0,0, me.momx + p.cmomx, me.momy + p.cmomy)
				local thrust
				if not wasspinning
					ang = Soap_ControlDir(p)
					S_StartSound(me,sfx_tk_sld)
					S_StartSound(me,sfx_tk_v00)
					
					thrust = 7*FU + (soap.accspeed)
					if thrust > 22*FU
						if (soap.accspeed < 22*FU)
							thrust = (22*FU - soap.accspeed) + soap.accspeed
						else
							thrust = 0
						end
					end
					
					thrust = FixedMul($,me.scale)
					if thrust > 0
						P_InstaThrust(me,ang,thrust)
						me.momx = $ + p.cmomx
						me.momy = $ + p.cmomy
						p.rmomx = me.momx
						p.rmomy = me.momy
					end
				end
				
				me.state = S_PLAY_SOAP_SLIP
				p.pflags = $|PF_SPINNING
				if not wasspinning
					P_MovePlayer(p)
					if not ((p.cmd.forwardmove) and (p.cmd.sidemove))
					and soap.accspeed + thrust < 14*FU
						P_InstaThrust(me,ang,9*me.scale)
						me.momx = $ + p.cmomx
						me.momy = $ + p.cmomy
						p.rmomx = me.momx
						p.rmomy = me.momy
					end
				end
				Soap_SquashMacro(p, {ease_func = "insine", ease_time = 12, strength = (FU/3), name = "soap_slide"})
				Soap_RemoveSquash(p, "landeffect")
				
				local start = (R_PointToAngle2(0,0,me.momx,me.momy) + ANGLE_180) - ANGLE_45
				local ang_frac = FixedDiv(90*FU, 12*FU)
				local dist = FixedDiv(me.radius,me.scale)
				for i = 0,8
					local fa = start + FixedAngle((ang_frac*i) + Soap_RandomFixedRange(-5*FU,5*FU))
					local dust = P_SpawnMobjFromMobj(me,
						P_ReturnThrustX(nil,fa, dist),
						P_ReturnThrustY(nil,fa, dist),
						0, MT_SOAP_DUST
					)
					dust.angle = fa
					P_Thrust(dust,fa, FixedMul(Soap_RandomFixedRange(1*FU,15*FU),me.scale))
					P_SetObjectMomZ(dust, Soap_RandomFixedRange(3*FU,15*FU))
					dust.scale = $ * 7/6
					
					Soap_WindLines(me,0,nil,nil, i < 4 and 1 or -1)
				end
				local angoff = ANGLE_45
				local dist = 20*FU
				local pushx = P_ReturnThrustX(nil, ang + ANGLE_90, 8*FU)
				local pushy = P_ReturnThrustY(nil, ang + ANGLE_90, 8*FU)
				for i = -1,1, 2
					local fx = P_SpawnMobjFromMobj(me,
						P_ReturnThrustX(nil, ang + angoff*i, dist) + pushx*i,
						P_ReturnThrustY(nil, ang + angoff*i, dist) + pushy*i,
						0, MT_SOAP_FREEZEGFX
					)
					fx.angle = (ang - ANGLE_180) - (angoff/2)*i
					fx.tracer = me
					
					fx.momx,fx.momy = me.momx/2,me.momy/2
					fx.momz = soap.rmomz
					fx.state = S_TAKIS_CDUST1
					fx.nofxadjust = true
				end
			--auto-lunge / auto lunge
			elseif me.state == S_PLAY_SOAP_SLIP
			--and soap.onGround
				dolunge(p,me,soap)
				me.state = S_PLAY_ROLL
			end
		end
	end
	
	--jump specials
	if (soap.jump)
		-- auto lunge part 2
		if (soap.jump == 1)
		and me.state == S_PLAY_SOAP_SLIP
		and not soap.onGround
			dolunge(p,me,soap)
		end
	end
	
	local waslunging = soap.lunge.lunged
	if soap.lunge.lunged
		if not (me.state == S_PLAY_JUMP or me.state == S_PLAY_ROLL)
			soap.lunge.lunged = false
		elseif me.state == S_PLAY_JUMP
			me.state = S_PLAY_ROLL
		end
	end
	
	if not (soap.noability & SNOABIL_CROUCH)
		if p.pflags & PF_JUMPED then p.pflags = $ &~PF_SPINNING end
		
		local reset = false
		local last = soap.last.anim.state
		if (me.state == S_PLAY_SOAP_SLIP and last ~= S_PLAY_SOAP_SLIP)
		or (me.state == S_PLAY_ROLL and last ~= S_PLAY_ROLL)
		or (soap.lunge.lunged ~= waslunging)
		or (soap.last.pflags & PF_SPINNING ~= p.pflags & PF_SPINNING)
			soap.setrolltrol = false
			reset = true
		end
		
		if ((p.pflags & PF_SPINNING)
		or soap.lunge.lunged)
			if not soap.setrolltrol
				if soap.onGround
				and (p.pflags & PF_SPINNING)
					p.thrustfactor = skins[p.skin].thrustfactor * (me.state == S_PLAY_SOAP_SLIP and 3 or 7)
				end
				if soap.lunge.lunged
					p.thrustfactor = 10
				end
			end
			soap.setrolltrol = true
		else
			if soap.setrolltrol or reset
				p.thrustfactor = skins[p.skin].thrustfactor
			end
			soap.setrolltrol = false
		end
	elseif soap.setrolltrol
		p.thrustfactor = skins[p.skin].thrustfactor
	end
	
	if me.state == S_PLAY_SOAP_SLIP
		local angle,thrust = Soap_SlopeInfluence(me,p, {
			allowstand = true, allowmult = true
		})
		if angle ~= nil
			P_Thrust(me,angle,thrust*3/4)
		end
		
		if soap.accspeed >= 4*FU
		and soap.onGround
			local chance = P_RandomChance(FU/3)
			if soap.accspeed >= 15*FU
				chance = true
			end
			
			--kick up dust
			if chance
				p.dashspeed = 100*FU
				P_DoSpinDashDust(p)
				if not (me.eflags & (MFE_UNDERWATER|MFE_TOUCHLAVA) == MFE_UNDERWATER)
					S_StartSound(me,sfx_s3k7e)
				end
			end
		elseif not soap.onGround
			P_PitchRoll(me, FU/10)
		end
	end
	
	--stuff to do while carried
	if (p.powers[pw_carry] == CR_NIGHTSMODE)
		squishme = false
		--wind effect
		local spd = 23*FU
		local accspeed = abs(FixedHypot(FixedHypot(me.momx,me.momy),me.momz))
		accelerative_speedlines(p,me,soap, accspeed, spd)
		
		local drilling = (p.drilltimer
							and p.drillmeter
							and not p.drilldelay)
							and (soap.jump)
							and (me.state == S_PLAY_NIGHTS_DRILL)
		
		--if accspeed >= spd and drilling then spawn_aura = true; end
		soap.accspeed = accspeed
	elseif p.powers[pw_carry] == CR_MACESPIN
		if me.state ~= S_PLAY_ROLL
			me.state = S_PLAY_ROLL
		end
	elseif p.powers[pw_carry] == CR_NONE
	and not (soap.pounding or (soap.rdashing and not soap.airdashed))
		accelerative_speedlines(p,me,soap, FixedDiv(R_PointTo3DDist(0,0,0,me.momx,me.momy,me.momz),me.scale), 40*FU)
		
		-- i think the wind lines here make you feel really aerodynamic and fast
		-- and cool
		if me.state == S_PLAY_RUN
		and not (leveltime % 12)
		and P_RandomChance(FU*3/4)
			Soap_WindLines(me)
		end
	--kinda annoying how you cant pound when exiting a dust devil
	elseif soap.last.carry == CR_DUSTDEVIL
		soap.sprung = true
	elseif p.powers[pw_carry] == CR_PTERABYTE
		if (soap.use == 1)
			Takis_DoClutch(p)
		end
		Takis_ResetHammerTime(p)
	elseif p.powers[pw_carry] == CR_MINECART	
		local cart = me.tracer
		
		local momx,momy = me.x - soap.last.x, me.y - soap.last.y
		soap.accspeed = FixedDiv(abs(FixedHypot(momx,momy)), me.scale)
		soap.rmomz = -(me.z - soap.last.z)
		if soap.use == 1
		and not (soap.inPain)
			Takis_DoClutch(p,cart)
		end
		
		--Moved here to remove a mobjthinker
		if (cart and cart.valid)
		and (cart.health and me.health)
			if soap.accspeed >= 30*cart.scale
			and P_IsObjectOnGround(cart)
				cart.momx = $*99/100
				cart.momy = $*99/100
			end
			
			if (soap.c2)
				p.powers[pw_carry] = CR_NONE
				
				p.mo.momx,p.mo.momy = cart.momx,cart.momy
				
				p.pflags = $|PF_JUMPED &~PF_THOKKED
				soap.dived = false
				
				P_SetObjectMomZ(me,16*FU)
				P_DoJump(p,true)
				p.mo.state = S_PLAY_SOAP_SLIP
				Soap_DoLunge(p, false)
				
				--TakisGiveCombo(p,takis,true)
				cart.target = nil
			end
		end
	elseif (p.powers[pw_carry] == CR_ROLLOUT)
		local rock = me.tracer
		
		-- fix this weird bug
		if (p.pflags & PF_JUMPED)
			p.pflags = $ &~(PF_THOKKED|PF_JUMPED)
			me.state = S_PLAY_WALK
			P_MovePlayer(p)
		end
		
		if (rock and rock.valid)
			if me.state == S_PLAY_FALL
			or me.state == S_PLAY_MELEE
				me.state = S_PLAY_STND
				P_MovePlayer(p)
			end
			
			if P_GetPlayerControlDirection(p) == 2
			and soap.accspeed >= 5*FU
				local skidsound = skins[TAKIS_SKIN].soundsid[SKSSKID]
				if not S_SoundPlaying(rock,skidsound)
				and not S_SoundPlaying(me,skidsound)
					S_StartSound(rock,skidsound)
				end
				
				rock.spriteyoffset = (2*FU)*((leveltime % 2) and 1 or -1)
				
				local sp = P_SpawnMobjFromMobj(rock,0,0,0,MT_SOAP_SPARK)
				sp.color = SKINCOLOR_GOLDENROD
				sp.adjust_angle = R_PointToAngle2(0,0, rock.momx, rock.momy) + FixedAngle(Soap_RandomFixedRange(-45*FU,45*FU))
				sp.adjust_angle = $ + ANGLE_180
				sp.angle = sp.adjust_angle
				sp.target = rock
				sp.dontdelete = true
				sp.spritexscale = FU
				sp.spriteyscale = FU * 3/4
				
				do --if (leveltime & 1)
					local spark = P_SpawnMobjFromMobj(rock,0,0,0,MT_SOAP_WALLBUMP)
					local speed = 12*rock.scale
					local limit = 28
					local my_ang = FixedAngle(Soap_RandomFixedRange(0,360*FU))
					
					P_InstaThrust(spark, my_ang, speed)
					P_SetObjectMomZ(spark, Soap_RandomFixedRange(3*FU,8*FU))
					
					P_SetScale(spark,rock.scale / 10, true)
					spark.destscale = rock.scale
					--5 tics
					spark.scalespeed = FixedDiv(rock.scale - rock.scale / 10, 5*FU)
					spark.color = SKINCOLOR_GOLDENROD
					spark.colorized = true
					spark.fuse = TR
					
					spark.spritexscale = FU * 3/2
					spark.spriteyscale = spark.spritexscale
					
					spark.random = P_RandomRange(-limit,limit) * ANG1
				end
				
				local friction = FU*21/22
				rock.momx,rock.momy = FixedMul($1,friction),FixedMul($2,friction)
			else
				S_StopSoundByID(rock, skins[TAKIS_SKIN].soundsid[SKSSKID])
				rock.spriteyoffset = 0
			end
		end
	elseif (p.powers[pw_carry] == CR_ROPEHANG)
		if soap.use
			hammer.lockout = -2
		end
	end
	
	if not soap.notCarried
		Takis_ResetHammerTime(p)
	end
	
	if soap.canceltime
		soap.canceltime = $ - 1
		if soap.canceltime == 0
			soap.lunge.lunged = false
			soap.lunge.angle = nil
		end
	end
	
	if (me.state == S_PLAY_GLIDE)
		P_PitchRoll(me, FU/5)
		if soap.accspeed > FU
			p.drawangle = R_PointToAngle2(0,0,me.momx,me.momy)
		else
			p.drawangle = me.angle
		end
		if (p.powers[pw_shield] & SH_NOSTACK) == SH_WHIRLWIND
			p.thrustfactor = 7
		else
			p.thrustfactor = 2
		end
		if (soap.swimmode)
			p.thrustfactor = 10
		end
		if (p.powers[pw_shield] & SH_NOSTACK == SH_FLAMEAURA)
			soap.noairdrag = max($, 4)
			me.momz = $ - P_GetMobjGravity(me) / 8
			
			ninjabelt_vfx(p,me,soap, NINJA_FRONT)
			if P_RandomChance(FU / 2)
				ninjabelt_vfx(p,me,soap, NINJA_FRONT)
			end
			
			ninjabelt_vfx(p,me,soap, NINJA_FLAME)
			ninjabelt_vfx(p,me,soap, NINJA_FLAME)
			ninjabelt_vfx(p,me,soap, NINJA_RING)
		end
		soap.setrolltrol = true
		me.momz = $ + P_GetMobjGravity(me) * 8/10
		
		-- jump out of a dive / cancel a dive
		if (soap.jump == 1 or soap.c1 == 1)
		and not (soap.noability & NOABIL_SLIDE)
		and not (soap.use)
		and not (soap.swimmode)
			me.state = S_PLAY_SOAP_SLIP
			p.pflags = $ &~(PF_JUMPED|PF_SHIELDABILITY)
			local prevspeed = soap.accspeed - 20*FU
			Soap_DoLunge(p, false)
			
			if (p.powers[pw_shield] & SH_NOSTACK) == SH_WHIRLWIND
				local thrust = 4 * FU
				thrust = $ + (11 * clamp(0, FixedDiv(prevspeed, 50*FU), FU))
				-- no movement inputs gives you a larger
				-- upwards thrust, just like actual sharktail
				if (p.cmd.forwardmove == 0 and p.cmd.sidemove == 0)
					me.momx = $ / 5
					me.momy = $ / 5
					thrust = $ * 17/10
					
					soap.sharktailfx = TAKIS_WDIVEVFX
				end
				
				Soap_ZLaunch(me, thrust, true)
				S_StartSound(me, sfx_wdjump)
				soap.divewhirl = TAKIS_WDIVEVFX
				p.pflags = $|PF_STARTJUMP|PF_JUMPDOWN
			else -- uhhm
				if (p.cmd.forwardmove == 0 and p.cmd.sidemove == 0)
					me.momx = $ / 5
					me.momy = $ / 5
					if (me.momz*soap.gravflip < 17*me.scale)
						Soap_ZLaunch(me, 17*FU)
					end
					
					p.pflags = $|PF_STARTJUMP|PF_JUMPDOWN
				end
			end
			soap.noability = $|NOABIL_DIVE
			soap.setrolltrol = false
			soap.canceltime = TR/2
		end
	end
	if (me.sprite2 == SPR2_MSC0)
	and (me.soap_bumpangle ~= nil)
		p.drawangle = me.soap_bumpangle
	end
	-- helmet provides better air control
	if (soap.helmeteffect) and (me.state == S_PLAY_FALL)
		local grav = P_GetMobjGravity(me)
		if me.momz*soap.gravflip > 0
			grav = $ * 3/5
		end
		me.momz = $ + grav
		p.thrustfactor = 0
		
		local ford = p.cmd.forwardmove
		local side = p.cmd.sidemove
		if (ford ~= 0 or side ~= 0)
			local wishangle = Soap_ControlDir(p)
			local wishspeed = FixedMul(p.normalspeed * 3/5, me.scale)
			local acceleration = FU/12
			if (me.eflags & MFE_UNDERWATER)
				acceleration = $ * 5/6
			end
			
			local addspeed = wishspeed - FixedHypot(me.momx,me.momy)
			if (addspeed >= 0)
				local accelspeed = FixedMul(acceleration, wishspeed)
				if accelspeed > addspeed then accelspeed = addspeed; end
				
				local momvec = Vec2.MobjMomToVec(me)
				wishangle = Vec2.SphereToCartesian($, 0)
				local x = momvec.x + FixedMul(accelspeed, wishangle.x)
				local y = momvec.y + FixedMul(accelspeed, wishangle.y)
				me.momx = x
				me.momy = y
			end
		end
		me.momx = FixedMul($, ORIG_FRICTION)
		me.momy = FixedMul($, ORIG_FRICTION)
	elseif (soap.helmeteffect)
		p.thrustfactor = skins[p.skin].thrustfactor
		soap.helmeteffect = false
	end
	
	p.charflags = $ &~(SF_RUNONWATER|SF_NOSKID)|(soap.lunge.effect and SF_NOSKID or 0)
	local noafterimages = true
	if not (soap.noability & NOABIL_AFTERIMAGE)
		if clutch.time
		/*
		or takis.glowyeffects
		or (takis.hammerblastdown and (me.momz*takis.gravflip <= -60*me.scale)
			and not takis.shotgunned)
		or (takis.drilleffect and takis.drilleffect.valid)
		*/
		or (clutch.nights)
		--or (takis.bashtime)
		/*
		or (p.inkart and (me.tracer and me.tracer.valid) and me.tracer.type == MT_TAKIS_KART_HELPER 
			and takis.accspeed >= 45*FU --FixedHypot(me.tracer.momx,me.tracer.momy) >= 45*FU
			and (true == false)
		)
		*/
		--or (takis.transfo & TRANSFO_BALL and takis.accspeed >= 50*FU)
		and ((me.health) or (p.playerstate == PST_LIVE))
			noafterimages = false
			clutch.time = $+1
			soap.afterimage = true
			p.powers[pw_strong] = $|STR_SPIKE
			
			if not (soap.bashspin)
				clutch.dustspawn = $ + FixedDiv(soap.accspeed,64*FU) / 4
				while clutch.dustspawn > FU
					clutch.dustspawn = $-FU
					if (soap.onGround)
					and (soap.accspeed >= 12*FU)
						local ang = p.drawangle
						local aoff = ANGLE_45
						local dist = 20*FU
						local pushx = P_ReturnThrustX(nil, ang + ANGLE_90, 4*FU)
						local pushy = P_ReturnThrustY(nil, ang + ANGLE_90, 4*FU)
						for i = -1,1, 2
							local fx = P_SpawnMobjFromMobj(me,
								P_ReturnThrustX(nil, ang + aoff*i, dist) + pushx*i + FixedDiv(me.momx, me.scale),
								P_ReturnThrustY(nil, ang + aoff*i, dist) + pushy*i + FixedDiv(me.momy, me.scale),
								0, MT_SOAP_FREEZEGFX
							)
							fx.tracer = me
							fx.destscale = me.scale / 10
							fx.angle = (ang - ANGLE_180) - (aoff/2)*i
							fx.momx,fx.momy = me.momx/4, me.momy/4
							fx.momz = soap.rmomz
							fx.state = S_TAKIS_CDUST1
							fx.nofxadjust = true
						end
					end
				end
			end
			
			--p.charflags = $|SF_CANBUSTWALLS
			--p.powers[pw_strong] = $|STR_WALL
			
			if Soap_DirBreak(p,me, R_PointToAngle2(0,0,me.momx,me.momy))
			and not (p.pflags & PF_SPINNING)
				generic_slingshot(p,me,soap)
				Soap_Hitlag.addHitlag(me, 10, false)
				Soap_DamageSfx(me, FU*3/4,FU,nil, {volume = 255/2})
				--S_StartSound(me,sfx_takmcn)
				Soap_StartQuake(20*FU, 19,
					{me.x,me.y,me.z},
					512*me.scale
				)
			end
			
			if (soap.accspeed >= skins[TAKIS_SKIN].normalspeed*2)
				-- running on water makes you lose all traction basically
				-- so you literally cant even run on water for long lol
				p.charflags = $|SF_RUNONWATER
			else
				if soap.onWater
					me.state = S_PLAY_FALL
				end
				
				p.charflags = $ &~(SF_RUNONWATER)
			end
			
			--if not (p.pflags & PF_SPINNING)
			/*
			if not (takis.glowyeffects)
			and not (takis.clutchingtime % 2)
				TakisCreateAfterimage(p,me)
			end
			*/
			soap.afterimage = true
			
			if (soap.accspeed > FU)
				p.runspeed = soap.accspeed - FU
			else
				p.runspeed = skins[TAKIS_SKIN].runspeed/2
			end
			
			/*
			if p.panim == PA_DASH
				TakisSpawnDust(me,
					p.drawangle+FixedAngle(P_RandomRange(-45,45)*FU+(P_RandomFixed()*((P_RandomChance(FU/2)) and 1 or -1))),
					P_RandomRange(0,-50),
					P_RandomRange(-1,2)*me.scale,
					{
						xspread = 0,--(P_RandomFixed()/2*((P_RandomChance(FU/2)) and 1 or -1)),
						yspread = 0,--(P_RandomFixed()/2*((P_RandomChance(FU/2)) and 1 or -1)),
						zspread = (P_RandomFixed()*((P_RandomChance(FU/2)) and 1 or -1)),
						
						thrust = P_RandomRange(0,-10)*me.scale,
						thrustspread = (P_RandomFixed()*((P_RandomChance(FU/2)) and 1 or -1)),
						
						momz = P_RandomRange(4,0)*P_RandomRange(3,10)*(me.scale/2),
						momzspread = ((P_RandomChance(FU/2)) and 1 or -1),
						
						scale = me.scale,
						scalespread = (P_RandomFixed()*((P_RandomChance(FU/2)) and 1 or -1)),
						
						fuse = 15+P_RandomRange(-5,5),
					}
				)
			end
			*/
		end
	end
	if noafterimages
		if not p.inkart
			p.charflags = $ &~(SF_RUNONWATER)
			if (p.charability2 == CA2_SOAPMOVE)
				p.runspeed = skins[TAKIS_SKIN].runspeed/2
			end
		end
		clutch.time = 0
	end
	
	--hammer blast thinker
	--hammerblast thinker
	--hammerblast stuff
	--this is a bad spot for this but eh fuck it
	if hammer.down
		hammerblast_thinker(p,me,soap)
	else
		p.powers[pw_strong] = $ &~(STR_SPRING|STR_HEAVY)
		/*
		if takis.transfo & TRANSFO_METAL
			p.powers[pw_strong] = $|STR_HEAVY
		end
		*/
		hammer.stuck = 0
		S_StopSoundByID(me,sfx_tk_fst)
		S_StopSoundByID(me,sfx_tk_hmd)
	end
	if hammer.lockout > 0
		hammer.lockout = $ - 1
	elseif hammer.lockout == -1
	and soap.onGround
		hammer.lockout = 0
	elseif hammer.lockout == -2
	and not (soap.use)
		hammer.lockout = 0
	end
	if hammer.jumped
		hammer.jumped = $+1
		if soap.onGround
			hammer.jumped = 0
		end
	end

	if not soap.afterimage
		if me.state == S_PLAY_DASH
			--doin this weird shit because there'd be a frame
			--where youd be in the walk state when above runspeed
			if (soap.accspeed) >= p.runspeed
				me.state = S_PLAY_RUN
			else
				me.state = S_PLAY_WALK
			end
			
			Soap_ResetState(p)
		end
	elseif not soap.bashspin
		if me.state == S_PLAY_WALK
		or me.state == S_PLAY_RUN
			me.state = S_PLAY_DASH
			Soap_ResetState(p)
			p.panim = PA_DASH
		end
	end
	
	--TODO: once state checkers like these are made, move this there
	if soap.sprung
	or Soap_BouncyCheck(p)
	or soap.onGround
	or (not soap.notCarried)
		if Soap_BouncyCheck(p)
			p.pflags = $ &~PF_THOKKED
		end
		
		soap.dived = false
	end
	
	--things to do while in pain
	if soap.inPain
		local ticker = leveltime/2
		local painflash = TR/2
		--not in actual hitlag but the "Invert" translation like
		--in wl4 seems a litle too harsh here
		if (soap.paintime < painflash)
			me.translation = (ticker & 1) and (Soap_Hitlag.hitlagTranslation) or nil
			soap.setpaintrans = true
			me.flags2 = $ &~MF2_DONTDRAW
		elseif (soap.paintime == painflash)
			me.translation = nil
			soap.setpaintrans = false
		end
		--soap.taunttime = 0
		
		--recovery jump
		if soap.paintime >= TR/2
		and (soap.jump == 1)
		and (soap.notCarried)
		and not (p.pflags & PF_JUMPSTASIS)
		--not in match!
		and not Soap_IsCompGamemode()
			p.pflags = $ &~(PF_JUMPED|PF_THOKKED)
			P_DoJump(p, true)
			do_jump_effect(p,me,soap)
			me.translation = nil
			soap.dived = false
		end
		soap.sprung = false
		soap.paintime = $ + 1

		--DAMMIT!!!
		if (me.soap_damagevar ~= nil)
		and not (me.hitlag)
			handle_knockback(p,me,soap)
		end
		if soap.paintime == 1 and (soap.hud.painsurge == 0)
		and (soap.accspeed >= 30*FU)
			local power = FU + FixedDiv(soap.accspeed, 40*FU)
			Soap_DamageSfx(me, soap.accspeed, 40*FU, nil, {
				ultimate = (not soap.inBattle) and true or false,
				nosfx = true
			})
			
			playknockoutsfx(p,me,soap)
			S_StartSound(me,sfx_sp_dm0)
			soap.hud.painsurge = 6
			
			me.state = S_PLAY_SOAP_KNOCKOUTDOLL
		end
	else
		soap.paintime = 0
		
		if soap.setpaintrans
			me.translation = nil
			soap.setpaintrans = false
		end
	end
	
	if soap.bashspin
	and not ((p.pflags & PF_SPINNING)
	or p.skidtime and me.state == S_PLAY_SKID
	or me.state == S_PLAY_SPRING
	or (soap.inPain))
	and me.health
		if me.state ~= S_PLAY_TAKIS_TORNADO
			me.state = S_PLAY_TAKIS_TORNADO
		end
		if soap.bashspin == 1 then soap.bashendangle = p.drawangle end
		p.drawangle = me.angle - (soap.bashspin*ANG30)
		soap.bashspin = $-1
	else
		soap.bashspin = 0
		
		if (p.powers[pw_carry] == CR_NONE or p.powers[pw_carry] == CR_ROLLOUT)
		and me.state == S_PLAY_TAKIS_TORNADO
			if me.health
				me.state = S_PLAY_DASH
				Soap_ResetState(p)
			end
			
			if hammer.jumped
				me.state = S_PLAY_SPIN
			end
		end
	end
	if not soap.bashspin then soap.bashendangle = nil end
	if soap.bashspin < 0 then soap.bashspin = 0 end
	
	if (soap.fx.uppercut_aura and soap.fx.uppercut_aura.valid)
		P_RemoveMobj(soap.fx.uppercut_aura)
		soap.fx.uppercut_aura = nil
	end
	if (soap.fx.dash_aura and soap.fx.dash_aura.valid)
		P_RemoveMobj(soap.fx.dash_aura)
		soap.fx.dash_aura = nil
	end
	
	-- i hate that i have to do this shit
	if (PTSR and PTSR.IsPTSR())
		p.vphysnspeed = skins[p.skin].normalspeed
		p.vphyslasttop = p.vphysnspeed
		p.hasnomomentum = true
		
		if (me.pizza_in or me.pizza_out)
			clutch.grace = max($, TR)
		end
	end
	
	Soap_VFX(p,me,soap, {
		squishme = squishme,
		was_pounding = washammering,
		halfsquish = washammering or hammer.down
	})
	Soap_DeathThinker(p,me,soap)
end)

addHook("PlayerHeight",function(p)
	if not (p and p.valid) then return end
	if not p.soaptable then return end
	if (skins[p.skin].name ~= TAKIS_SKIN) then return end
	local me = p.realmo
	if not (me and me.valid) then return end
	
	if me.state == S_PLAY_GLIDE
	or me.state == S_PLAY_SPINDASH
		return P_GetPlayerSpinHeight(p)
	end
end)
addHook("PlayerCanEnterSpinGaps",function(p)
	if not (p and p.valid) then return end
	if not p.soaptable then return end
	if (skins[p.skin].name ~= TAKIS_SKIN) then return end
	local me = p.realmo
	if not (me and me.valid) then return end

	if me.state == S_PLAY_GLIDE
	or me.state == S_PLAY_SPINDASH
		return true
	end
end)

--jump effect
addHook("JumpSpecial", function(p)
	if p.mo.skin ~= TAKIS_SKIN then return end
	
	local me = p.mo
	local soap = p.soaptable
	
	if not soap then return end
	
	local candoeffect = true
	if soap.jump > 1 then candoeffect = false; end
	if (p.pflags & PF_THOKKED) then candoeffect = false; end
	if (soap.jumptime > 0) then candoeffect = false; end
	if p.inkart then candoeffect = false; end
	if (p.pflags & PF_JUMPSTASIS) then candoeffect = false; end
	if (p.pflags & (PF_JUMPED|PF_STARTJUMP) == PF_JUMPED) then candoeffect = false; end
	if (p.jumpfactor <= 0) then candoeffect = false; end
	if (me.ceilingz - me.floorz <= me.height - 1) then candoeffect = false; end
	
	if me.soap_forcejumpeffect
		me.soap_forcejumpeffect = nil
		candoeffect = true
	end
	if not candoeffect then return end
	
	if soap.onGround
	or me.soap_jumpeffect
		do_jump_effect(p,me,soap)
		soap.dived = false
		
		dolunge(p,me,soap, true)
		if soap.lunge.lunged
			me.state = S_PLAY_ROLL
		end
	end
end)

--double jump
addHook("AbilitySpecial", function(p)
	if p.mo.skin ~= TAKIS_SKIN then return end
	
	local soap = p.soaptable
	
	if p.charability ~= CA_DOUBLEJUMP then return end
	if (p.pflags & PF_THOKKED) then return end
	if (p.pflags & PF_JUMPSTASIS)
		return true
	end
	if soap.inPain
		return true
	end
	
	local me = p.mo
	
	P_DoJump(p,false)
	S_StopSoundByID(me,skins[TAKIS_SKIN].soundsid[SKSJUMP])
	
	local jfactor = min(FixedDiv(p.jumpfactor,skins[TAKIS_SKIN].jumpfactor),FU)
	Soap_ZLaunch(p.mo,FixedMul(12*FU,jfactor))
	
	me.state = S_PLAY_ROLL
	Soap_DustRing(me,
		dust_type(me), P_RandomRange(8,14),
		{me.x,me.y,me.z},
		me.radius / 2,
		16*me.scale,
		me.scale * 3/2,
		me.scale / 2,
		false,
		dust_noviewmobj
	)

	--wind ring
	S_StartSoundAtVolume(me,sfx_tk_djm,4*255/5)
	if soap.inWater
		S_StartSound(me,sfx_splash)
	end
	
	local ease_time = 8
	local ease_func = "outsine"
	Soap_AddSquash(p, {
		ease_func = ease_func,
		start_v = -FU*7/10,
		end_v = 0,
		time = ease_time
	}, {
		ease_func = ease_func,
		start_v = FU/2,
		end_v = 0,
		time = ease_time
	})
	Soap_RemoveSquash(p, "landeffect")
	me.soap_jumpdust = 4
	
	p.pflags = $|(PF_JUMPED|PF_JUMPDOWN|PF_THOKKED|PF_STARTJUMP) & ~(PF_SPINNING|PF_STARTDASH)
	return true
end)

--pvp
--shitty battlemod
-- fucking stupid cocksucking motherfucking BattleMod
addHook("PlayerCanDamage",function(p)
	local me = p.mo
	if not (me and me.valid) then return end
	if (me.skin ~= TAKIS_SKIN) then return end
	local soap = p.soaptable
	
	if (soap.afterimage)
		return true
	end
end)

Takis_Hook.addHook("MoveBlocked",function(me,thing,line, goingup)
	local p = me.player
	local soap = p.soaptable
	
	if me.skin ~= TAKIS_SKIN then return end
	if me.soap_tumble then return end
	
	if not (me.health)
	or (me.state == S_PLAY_SOAP_KNOCKOUTDOLL and not PSO)
	and not (p.spectator or p.playerstate == PST_REBORN)
		Soap_Bump(me,thing,line)
		return
	end
	
	if not (me.state == S_PLAY_DASH or me.state == S_PLAY_TAKIS_TORNADO or me.state == S_PLAY_GLIDE) then return end
	if goingup then return end
	
	if ((thing and thing.valid) or (line and line.valid and P_LineIsBlocking(me,line)))
		soap.rdashing = false
		if soap.airdashed
			soap.noairdashforme = true
		end
		
		local bonkeffect
		local lessbump = false
		if not soap.onGround
			local wasgliding = (me.state == S_PLAY_GLIDE)
			me.state = S_PLAY_FALL
			
			if wasgliding
				-- TODO: these need unique sprites
				me.sprite2 = SPR2_MSC0
				P_MovePlayer(p) -- resets height
				
				-- no shield = bonk
				if (p.powers[pw_shield] & SH_NOSTACK == 0)
					soap.hammer.lockout = TR / 2
					me.tics = soap.hammer.lockout
					P_SetObjectMomZ(me, 7*FU)
				else
					me.momx = $ / 2
					me.momy = $ / 2
					lessbump = true
					
					me.state = S_PLAY_FALL
					P_SetObjectMomZ(me, 18*FU)
					soap.helmeteffect = true
				end
				
				local spr_scale = FU * 7/6
				local top_layer = P_SpawnMobjFromMobj(me, 0,0,0, MT_PARTICLE)
				top_layer.state = S_SOAP_HITM_RSPRK
				top_layer.spritexscale = FixedMul($, spr_scale)
				top_layer.spriteyscale = top_layer.spritexscale
				top_layer.renderflags = $|RF_NOCOLORMAPS|RF_FULLBRIGHT|(P_RandomChance(FU/2) and RF_HORIZONTALFLIP or 0)
				top_layer.translation = "AllYellow"
				
				bonkeffect = P_SpawnMobjFromMobj(me, 0,0, FixedDiv(me.height, me.scale), MT_PARTICLE)
				bonkeffect.scale = $ * 2
				bonkeffect.spritexscale = FU / 2
				bonkeffect.spriteyscale = bonkeffect.spritexscale
				bonkeffect.flags = $ &~MF_NOGRAVITY
				bonkeffect.state = S_TAKIS_BONKFX1
				bonkeffect.drawonlyforplayer = p
				bonkeffect.renderflags = $|RF_NOCOLORMAPS|RF_ALWAYSONTOP
				P_SetObjectMomZ(bonkeffect, 4 * FU)
				
				S_StartSound(me, sfx_tk_bnk)
			end
		else
			me.state = S_PLAY_WALK
		end
		soap.canuppercut = true
		soap.uppercutted = false
		
		P_StartQuake(5*FU, 8, {me.x,me.y,me.z}, 512*me.scale)
		S_StartSound(me, sfx_s3k49)
		Soap_SpawnBumpSparks(me, thing, line)
		
		local bumped = false
		if (line and line.valid)
			local line_ang = R_PointToAngle2(
				line.v1.x, line.v1.y, line.v2.x, line.v2.y
			)
			local speed = FixedDiv(20*me.scale, me.friction) + FixedHypot(p.cmomx,p.cmomy)
			speed = $ + abs(FixedMul(
				R_PointToDist2(0,0,me.momx,me.momy) * 3/4,
				sin(line_ang - R_PointToAngle2(0,0,me.momx,me.momy))
			))
			local ang = line_ang - ANGLE_90*(P_PointOnLineSide(me.x,me.y, line) and 1 or -1)
			P_Thrust(me,
				ang,
				-speed
			)
			me.soap_bumpangle = ang
			
			soap.linebump = max($, 12)
			bumped = true
		else
			local ang = R_PointToAngle2(me.x,me.y, thing.x,thing.y)
			local speed = R_PointToDist2(0,0,thing.momx,thing.momy) + FixedMul(
				20*FU, FixedSqrt(FixedMul(thing.scale,me.scale))
			)
			if soap.onGround then speed = FixedDiv($, me.friction) end
			P_InstaThrust(me, ang, -speed)
			me.soap_bumpangle = ang
			
			soap.linebump = max($, 12)
			bumped = true
		end
		if (bonkeffect and bonkeffect.valid)
			P_Thrust(bonkeffect, me.soap_bumpangle + ANGLE_90, Soap_RandomFixedRange(-4 * me.scale, 4 * me.scale))
		end
		if lessbump
			me.momx = $ / 4
			me.momy = $ / 4
		end
		if bumped then return true end
	end
end)

local ease_inquart = ease.inquart
local function handleBump(p,me,thing)
	local soap = p.soaptable
	if (p.powers[pw_super] or soap.isSolForm or p.powers[pw_invulnerability]) then return end
	if soap.nodamageforme > 2 then return end
	
	local max_speed = (skins[p.skin].normalspeed + soap._maxdash)
	local speed_add = FixedMul(
		ease_inquart(
			FixedDiv(min(soap.accspeed, p.normalspeed), max_speed),
			0,FU
		),
		max_speed
	)
	speed_add = max($ - 3*FU, 0)
	
	if not (thing.flags & MF_MONITOR)
		if not (thing.flags & MF_NOGRAVITY)
			Soap_ZLaunch(thing, FixedMul(3*FU + speed_add/5, me.scale))
			P_Thrust(thing,
				R_PointToAngle2(thing.x,thing.y, me.x,me.y),
				FixedMul(3*FU + speed_add, -me.scale)
			)
		end
		if not (thing.player and thing.player.valid)
			Soap_Hitlag.stunEnemy(thing, (TR*3/2) + (speed_add / FU / 5))
		else
			P_MovePlayer(thing.player)
			thing.state = S_PLAY_FALL
		end
	end
	
	Soap_SpawnBumpSparks(me,thing)
	P_InstaThrust(me,
		R_PointToAngle2(me.x,me.y, thing.x,thing.y),
		-5 * thing.scale
	)
	Soap_ZLaunch(me, 3*thing.scale)
	P_MovePlayer(p)
	S_StartSound(me, sfx_s3k49)
	
	soap.nodamageforme = 5
	p.powers[pw_nocontrol] = 5
	p.skidtime = TR/2
	if p.powers[pw_carry] == CR_NONE
		me.state = S_PLAY_SKID
		me.tics = p.skidtime
	end
	soap.fakeskidtime = p.skidtime
	p.pflags = $ &~PF_SPINNING
	
	if P_IsLocalPlayer(p)
		S_StartSound(me, sfx_skid)
	end
end

local function dotumble(p)
	local me = p.mo
	me.soap_tumble = true
	me.soap_tumble_oldmomz = me.momz
end

local function try_pvp_collide(me,thing)
	if not (me and me.valid) then return end
	if not (thing and thing.valid) then return end
	
	--??? why?
	if not me.health then return end
	if not thing.health then return end
	
	--players only
	if (me.type ~= MT_PLAYER) then return end
	if not (me.player and me.player.valid) then return end
	if (me.tracer == thing) then return end
	
	local p = me.player
	local soap = p.soaptable
	
	if not soap then return end
	if me.skin ~= TAKIS_SKIN then return end
	if (soap.damagedealtthistic > SOAP_MAXDAMAGETICS) then return end
	if soap.inPain or P_PlayerInPain(p) then return end
	
	local DealDamage = (p.powers[pw_super] or soap.isSolForm or p.powers[pw_invulnerability]) and P_KillMobj or P_DamageMobj
	local damagetype
	local shield = p.powers[pw_shield] & SH_NOSTACK
	if (shield & SH_PROTECTELECTRIC)
		damagetype = DMG_ELECTRIC
	end
	if (shield & SH_PROTECTFIRE)
		damagetype = DMG_FIRE
	end
	if (shield & SH_PROTECTWATER)
		damagetype = DMG_WATER
	end
	if (shield == SH_ARMAGEDDON)
		damagetype = DMG_ELECTRIC
	end
	
	local checkforundamage = true
	if (p.powers[pw_super] or p.powers[pw_invulnerability]) then checkforundamage = false; end
	if (thing.type == MT_ROLLOUTROCK and me.tracer ~= thing) then checkforundamage = false; end
	
	--if the thing we're killing ISNT a player, then theyre probably an enemy
	local candamagemobj = false
	if (thing.type ~= MT_PLAYER)
	or not (thing.player and thing.player.valid)
		candamagemobj = Soap_CanDamageEnemy(p, thing)
		if not P_PlayerCanDamage(p, thing)
			candamagemobj = false
		end
	end
	
	-- enemies get extra leeway for damaging
	local testmobj = me
	if (p.powers[pw_carry] == CR_ROLLOUT)
		testmobj = me.tracer
	end
	if not Soap_ZCollide(testmobj,thing, candamagemobj) then return end
	
	if (thing.player and thing.player.valid)
		candamagemobj = Soap_CanHurtPlayer(p, thing.player)
		if candamagemobj
			if not (thing.player.soaptable) then return end
			if thing.player.soaptable.iwashitthistic then return end
			thing.player.soaptable.iwashitthistic = true
			DealDamage = P_DamageMobj
		end
	end
	if not candamagemobj then return end
	
	local thinghit = false
	soap.damagedealtthistic = $ + 1
	if (me.sixsev_super and me.sixsev_super >= 3*TR)
	and not (thing.hitlag)
		Soap_DamageSfx(thing,FU*3/4,FU)
		Soap_ImpactVFX(thing, me, nil,nil,nil,nil, damagetype)
		local angleto = R_PointToAngle2(thing.x,thing.y, me.x,me.y)
		
		if (thing.player and thing.player.valid)
			local play = thing.player
			play.powers[pw_flashing] = 0
			P_ResetPlayer(play)
			thing.state = S_PLAY_PAIN
			play.drawangle = angleto
			
			dotumble(play)
			P_Thrust(thing, angleto, -FixedMul(30*FU, me.scale))
			if P_IsObjectOnGround(thing)
				thing.z = $ + P_MobjFlip(thing)
			end
			P_SetObjectMomZ(thing, 45*FU, true)
			play.powers[pw_flashing] = flashingtics
		else
			P_DamageMobj(thing, me,me)
		end
		
		Soap_Hitlag.addHitlag(thing, TR/2, true)
		return
	end
	
	--if the thing we're killing ISNT a player, then theyre probably an enemy
	--hit by clutch
	if (soap.afterimage)
	and not (thing.type == MT_ROLLOUTROCK and me.tracer == thing)
		local coulddamage = DealDamage(thing, me,me, nil, damagetype)
		if not coulddamage
		and not (me.hitlag)
		and checkforundamage
			Soap_Bump(me, thing, nil, false)
			if soap.clutch.misfire
				soap.clutch.misfire = CLUTCH_MISFIRE
			end
			return
		end
		
		local power = FixedMul(10*FU + max(soap.accspeed - 20*FU,0), me.scale)
		local hitlag_tics = 6
		
		if generic_slingshot(p,me,soap)
			hitlag_tics = $ + FixedDiv(soap.accspeed, 50*FU) / FU
			Soap_Hitlag.addHitlag(me, hitlag_tics, false)
			Soap_DamageSfx(thing, FU*3/4,FU,damagetype, {volume = 255/2})
			S_StartSoundAtVolume(me, sfx_tk_hml, 255*3/4)
			S_StartSound(me, sfx_sp_kil)
			S_StartSound(me, sfx_sp_smk)
			
			P_StartQuake(power * 3/4, hitlag_tics + 3,
				{me.x, me.y, me.z},
				512*me.scale + power
			)
			power = $ * 2
		else
			Soap_Hitlag.addHitlag(me, hitlag_tics/2, false)
			Soap_DamageSfx(thing, power, 60*FU, damagetype)
			P_StartQuake(power/2, hitlag_tics,
				{me.x, me.y, me.z},
				512*me.scale + power
			)
			if soap.clutch.misfire
				soap.clutch.misfire = CLUTCH_MISFIRE
			end
		end
		Soap_ImpactVFX(thing,me, nil,FixedDiv(power,100*FU),nil,nil, (shield == SH_ARMAGEDDON) and DMG_NUKE or damagetype)
		
		if (thing and thing.valid and thing.type == MT_ROLLOUTROCK)
			hitlag_tics = $ / 2
		end
		if (thing and thing.valid)
		and (thing.health)
		and not (thing.flags & MF_MONITOR)
			Soap_Hitlag.addHitlag(thing, hitlag_tics, true)
			if not (thing.flags & MF_NOGRAVITY)
				Soap_ZLaunch(thing, 5*FU)
			end
		end
		Soap_SpawnBumpSparks(me, thing, nil, true)
		thinghit = true
	end

	-- just so you wont miss out on amps
	local basicdamage = (p.powers[pw_super] or p.powers[pw_invulnerability] or (p.pflags & PF_SPINNING))
		and not (thing.player and thing.player.valid)
		and not (thing == me.target or thing == me.tracer)
	
	if basicdamage and not thinghit
	and not (DealDamage(thing, me,me, nil,damagetype) == false and checkforundamage)
		Soap_ImpactVFX(thing,me, nil, FU/3, nil,nil, (shield == SH_ARMAGEDDON) and DMG_NUKE or damagetype)
		Soap_DamageSfx(thing, FU/3, 2*FU, damagetype)
		Soap_SpawnBumpSparks(me, thing, nil, true)
		
		if (thing and thing.valid and thing.flags & MF_BOSS and (thing.health <= 0))
			S_StartSound(me, sfx_sp_kco)
			soap.hud.painsurge = 6
		end
		thinghit = true
	end
	
	if thinghit and (thing and thing.valid and thing.type == MT_ROLLOUTROCK)
		thing.soap_flingcooldown = max((thing.hitlag or 0)* 2, 10)
		thing.takis_flingme = false
		return
	end

	if thinghit and (thing and thing.valid and thing.health) and not (thing.flags & MF_BOSS)
	and not (thing.type == MT_PLAYER)
		Soap_Hitlag.stunEnemy(thing, TR * 3/2, true)
	end
end

addHook("MobjMoveCollide",try_pvp_collide,MT_PLAYER)
addHook("MobjCollide",try_pvp_collide,MT_PLAYER)

addHook("MobjMoveCollide",function(rock,thing)
	if not (rock.tracer and rock.tracer.valid and rock.tracer.player) then return end
	local me = rock.tracer
	if not (me.skin == TAKIS_SKIN) then return end
	if (me == thing) then return end
	
	return try_pvp_collide(me,thing)
end,MT_ROLLOUTROCK)
-- addHook("MobjCollide",try_pvp_collide,MT_PLAYER)

--various effects
local function GetMaceSpeed(mace)
	local center = mace.hprev
	if not (center and center.valid) then return 0; end
	
	local last = nil
	repeat
		last = center
		center = center.hprev
	until (center == nil)
	center = last
	
	local dist = (mace.info.speed) and mace.info.speed or mobjinfo[MT_SMALLMACECHAIN].speed
	dist = (center.scale == FU) and dist or FixedMul($, center.scale)
	return dist
end

local function get_inf_speed(me,inf,sor)
	local default = 0
	if (inf.flags & MF_MISSILE)
	and (inf.type ~= MT_TNTBARREL)
		if ((inf.flags2 & MF2_SCATTER) and sor)
			local dist = FixedHypot(FixedHypot(sor.x - me.x, sor.y - me.y),sor.z - me.z)
			dist = 128*inf.scale - dist/4
			if dist < 4*inf.scale
				dist = 4*inf.scale
			end
			default = dist
		elseif ((inf.flags2 & MF2_EXPLOSION) and sor)
			if (inf.flags2 & MF2_RAILRING)
				default = 38*inf.scale
			else
				default = 30*inf.scale
			end
		elseif inf.flags2 & MF2_RAILRING
			default = 45*inf.scale
		end
	elseif inf.type == MT_SMALLMACE or inf.type == MT_BIGMACE
		default = GetMaceSpeed(inf)
		--default = R_PointTo3DDist(inf.last_x,inf.last_y,inf.last_z, inf.x,inf.y,inf.z)
	elseif inf.type == MT_TNTBARREL or inf.type == MT_PROXIMITYTNT
		default = 70 * inf.scale
	end
	--return max(default, R_PointTo3DDist(0,0,0,inf.momx,inf.momy,inf.momz))
	-- mmmaybe dont factor momz if we're using it now...
	return max(default, R_PointToDist2(0,0,inf.momx,inf.momy)), max(default, R_PointTo3DDist(0,0,0,inf.momx,inf.momy,inf.momz))
end

--handle soap damage
addHook("MobjDamage", function(me,inf,sor,dmg,dmgt)
	if not (me and me.valid) then return end
	if me.skin ~= TAKIS_SKIN then return end
	
	local p = me.player 
	local soap = p.soaptable

	if (Event_CharOnDamage.numhooks)
		local events = Event_CharOnDamage.events
		for i = 1, Event_CharOnDamage.numhooks
			local short = Takis_Hook.tryRunHook("Char_OnDamage", events[i], me,inf,sor,dmg,dmgt)
			
			-- does not short out the calling MobjDamage
			if short == true then return; end
		end
	end
	
	if ((p.powers[pw_flashing])
	and (p.powers[pw_carry] == CR_NIGHTSMODE))
		return
	end

	if p.ptsr and p.ptsr.outofgame then return end
	if (p.guard ~= nil and (p.guard == 1)) then return end
	p.pflags = $ &~(PF_THOKKED|PF_JUMPED|PF_SHIELDABILITY)
	
	local power = 0
	local inf_speed, threshold = 0
	--S_StartSoundAtVolume(me,sfx_sp_smk,255*3/4)
	S_StartSound(me,sfx_sp_dmg)
	if Soap_IsLocalPlayer(p)
		Soap_StartQuake((20 + p.timeshit*3/2)*FU, 16 + 4*(p.losstime / (10*TR)),
			nil,
			512*me.scale
		)
	end
	
	me.soap_inf = inf
	me.soap_sor = sor
	
	if (inf and inf.valid)
		--default speeds
		local dokb = true
		inf_speed, threshold = get_inf_speed(me,inf,sor)
		if CV.kbmul.value ~= FU -- lullll
			inf_speed = FixedMul($, CV.kbmul.value)
			threshold = FixedMul($, CV.kbmul.value)
		end
		
		power = FU + FixedDiv(inf_speed, 30*me.scale)
		if Soap_IsCompGamemode()
			if (inf.flags & MF_MISSILE)
				dokb = false
			end
		elseif (inf.player and inf.player.valid)
			inf_speed = $ / 2
		end
		
		local momz = abs(inf.momz) + abs(inf_speed/2)
		--							 ^^^
		-- that part should probably adjust relative to momz
		-- so that there wont be an excessive amount of upwards
		-- knockback
		if soap.taunt.tics
			inf_speed = $ * 4
			momz = $ * 8 -- x8 to revert the / 4 from um
			--				why are we dividing by 4 again?
		end
		if dokb and FixedHypot(inf_speed, momz) < 4 * inf.scale
			dokb = false
		end
		
		if (SOAP_DEBUG and SOAP_DEBUG & DEBUG_KNOCKBACK)
			printf(
				"%s suffered knockback: (%d)\n"..
				"\tinf_speed: %f\n"..
				"\tinf.momz:  %f\n"..
				"\tknockback speed: %f\n"..
				"\tknockback thres: %f\n"..
				"\tknockback momz:  %f\n"..
				"\tdo knockback? %s",
				
				p.name, leveltime,
				inf_speed, inf.momz,
				inf_speed, threshold, momz,
				(dokb) and "yes" or "no"
			)
		end
		
		if dokb
			me.soap_damagevar = {
				ang = R_PointToAngle2(inf.x,inf.y, me.x,me.y),
				momz = momz + 8*me.scale,
				speed = inf_speed,
				threshold = threshold
			}
			if inf_speed >= 30*me.scale
				soap.hud.painsurge = 6
			end
		end
	end
	
	if (dmgt == DMG_FIRE)
		soap.firepain = TR * 2
		S_StartSound(me, sfx_s3kc2s)
		S_StartSound(me, sfx_s248)
		S_StartSound(me, sfx_s233)
		S_StartSound(me, sfx_s3kcds)
	elseif (dmgt == DMG_ELECTRIC)
		soap.elecpain = TR * 3/2
		S_StartSound(me, sfx_buzz2)
		S_StartSound(me, sfx_s250)
	end
	
	--printf("damage:\n%f\n%f", power, inf_speed)
	Soap_DamageSfx(me, inf_speed, 30*me.scale, dmgt, {
		ultimate = (not soap.inBattle) and true or false,
		nosfx = true,
		vol = 255
	})
	Soap_ImpactVFX(me, inf, nil, power, nil,nil, dmgt)
	while (power > FU)
		Soap_ImpactVFX(me, inf, 2*FU, power, nil,nil, dmgt)
		power = $ - FU/2
	end
	
	me.state = S_PLAY_PAIN
	if not G_IsSpecialStage()
	and not me.hitlag
		Soap_Hitlag.addHitlag(me, 10 + (inf_speed/FU/2), true, false)
	end
end,MT_PLAYER)

--soap death hook
--soap died by thing
addHook("MobjDeath", function(me,inf,sor,dmgt)
	if not (me and me.valid) then return end
	if me.skin ~= TAKIS_SKIN then return end
	if not (me.player and me.player.valid) then return end
	
	local p = me.player 
	local soap = p.soaptable
	
	me.soap_inf = inf
	me.soap_sor = sor
	
	soap.deathtype = dmgt
	--ehh whatever
	if (me.eflags & MFE_UNDERWATER)
		soap.deathtype = DMG_DROWNED
	end
	if P_InSpaceSector(me)
		soap.deathtype = DMG_SPACEDROWN
	end
	
	if (Event_CharOnDeath.numhooks)
		local events = Event_CharOnDeath.events
		for i = 1, Event_CharOnDeath.numhooks
			local short = Takis_Hook.tryRunHook("Char_OnDeath", events[i], me,inf,sor,dmgt)
			
			-- does not short out the calling MobjDamage
			if short == true then return; end
		end
	end
	
	if (sor and sor.valid)
		local killer = sor
		if (inf and inf.valid) then killer = inf; end
		
		local speed = get_inf_speed(me,killer,sor)
		if (sor.flags & MF_BOSS)
			me.z = $ + FU*soap.gravflip
			P_InstaThrust(me, R_PointToAngle2(killer.x,killer.y,me.x,me.y), speed)
			P_SetObjectMomZ(me, 12*FU)
			
			me.soap_knockout = true
			me.soap_knockout_speed = {
				me.momx,me.momy,me.momz
			}
			
			p.drawangle = R_PointToAngle2(me.x,me.y,killer.x,killer.y)
			soap.deathtype = 0
			return
		end
		
		local cando = true
		if (Soap_IsCompGamemode)
		and (sor.flags & MF_BOSS == 0)
			cando = false
		end
		
		if speed >= 30*me.scale
		and cando
			me.soap_knockout = true
			me.soap_knockout_speed = {
				me.momx,me.momy,me.momz
			}
			soap.deathtype = 0
			soap.hud.painsurge = 6
		end
	end
end)

Takis_Hook.addHook("PostThinkFrame",function(p)
	local me = p.mo
	local takis = p.soaptable

	if not (me and me.valid) then return end
	if me.skin ~= TAKIS_SKIN then return end
	if (me.flags & MF_NOTHINK) then return end
	
	local clutch = takis.clutch
	if p.bumpertime
		if p.powers[pw_carry] == CR_NIGHTSMODE
			if p.bumpertime > takis.lastbumper
			and clutch.nights <= (TR/2) - 2
				S_StartSoundAtVolume(me,sfx_tk_cl3,220)
			end
			
			if (me.state ~= S_PLAY_TAKIS_TORNADO)
				me.state = S_PLAY_TAKIS_TORNADO
			end
			if not clutch.nights
				--other way
				if (p.flyangle > 90)
				and (p.flyangle < 270)
					me.rollangle = $ + ANGLE_90
				else
					me.rollangle = $ - ANGLE_90
				end
				if p.flyangle == 90
					me.rollangle = 0
				elseif p.flyangle == 270
					me.rollangle = ANGLE_180
				end
			end
		else
			Takis_ResetHammerTime(p)
			takis.dived = false
		end
	end
	takis.lastbumper = p.bumpertime
	
	--do we really need to spin anymore if the frames spin?
	if (me.sprite2 == SPR2_NADO)
		takis.nadotime = ($ + 1) % skins[p.skin].sprites[SPR2_NADO].numframes
		me.frame = (($ &~FF_FRAMEMASK) + takis.nadotime)
	else
		takis.nadotime = 0
	end
	
	if me.sprite2 == SPR2_STUN
		p.drawangle = $ - ANG15
	end

	if (me.state == S_PLAY_WAIT)
	and (me.sprite2 == SPR2_WAIT)
		if not takis.waittics
			takis.waitframe = P_RandomRange(A, skins[p.skin].sprites[SPR2_WAIT].numframes - 1)
		end
		takis.waittics = $+1
		me.tics = -1
		me.anim_duration = 0
		me.frame = ($ &~FF_FRAMEMASK)|takis.waitframe
		
		if takis.waittics >= TR + P_RandomRange(0,TR)
			me.state = S_PLAY_STND
			me.tics = $ + P_RandomRange(TR,8*TR)
		end
	else
		takis.waittics = 0
	end
end)

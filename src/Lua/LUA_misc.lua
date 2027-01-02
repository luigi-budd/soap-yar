local CV = SOAP_CV

local AI_MINALPHA = FU/4
addHook("MobjThinker",function(ai)
	if (ai.target and ai.target.valid
	and ai.target.hitlag)
	and ai.checkedit
		return true
	end
	
	ai.frame = (ai.takis_frame or A)
	
	if CV.ai_style.value == 3 then
		if (leveltime/4) & 1 then
			ai.flags2 = $|MF2_DONTDRAW
		else
			ai.flags2 = $ &~MF2_DONTDRAW
		end
	else
		local sine = abs(sin(FixedAngle(leveltime*FU*10)))
		ai.alpha = AI_MINALPHA + max(sine - AI_MINALPHA, 0)
		ai.flags2 = $ &~MF2_DONTDRAW
	end
	
	ai.checkedit = true
end,MT_SOAP_AFTERIMAGE)

--this isnt hardcode so get the state_t from states
local halftics = states[mobjinfo[MT_SOAP_SPEEDLINE].spawnstate].tics/2
addHook("MobjThinker",function(wind)
	if not (wind and wind.valid) then return end
	if (wind.source and wind.source.valid and wind.source.hitlag)
		return true
	end
	
	if wind.topwind
	and (wind.source and wind.source.valid)
		local me = wind.source
		local ang = wind.movedir
		P_MoveOrigin(wind,
			me.x + P_ReturnThrustX(nil, ang, wind.offset),
			me.y + P_ReturnThrustY(nil, ang, wind.offset),
			me.z + wind.offsetz
		)
		wind.offsetz = $ + (wind.source.scale / 5 * P_MobjFlip(me))
		wind.angle = ang + ANGLE_90
		wind.movedir = $ - FixedAngle(35*FU)
	end
end,MT_SOAP_SPEEDLINE)

local BLANKOFFSET = {x = 0, y = 0, z = 0}
addHook("MobjThinker",function(bump)
	if not (bump and bump.valid) then return end
	local me = bump.target
	if (me and me.valid)
		if me.hitlag
			return true
		end
	end
	
	-- this is just much better
	local nofadein = false
	if (bump.fusefade ~= nil) and bump.fuse < bump.fusefade
		bump.alpha = $ - (FU / bump.fusefade)
		nofadein = true
	end
	if (bump.fusesquish ~= nil)
	and bump.fuse <= bump.fusesquish
		local frac = FU - FixedDiv(bump.fuse*FU, bump.fusesquish*FU)
		bump.spriteyscale = ease.outquad(frac, FU, 0)
	end
	if (bump.movefactor ~= FU)
		bump.momx = FixedMul($, bump.movefactor)
		bump.momy = FixedMul($, bump.movefactor)
		if bump.movefactoraffectsz
			bump.momz = FixedMul($, bump.movefactor)
		end
	end
	if (bump.alphafadein ~= nil) and bump.alpha < FU and not nofadein
		bump.alpha = clamp(0, $ + bump.alphafadein, FU)
	end
	if (bump.xstretch ~= nil)
		bump.spritexscale = $ + bump.xstretch
	end
	if (bump.ystretch ~= nil)
		bump.spriteyscale = $ + bump.ystretch
	end
	if (bump.anglechange)
		bump.angle = $ + bump.anglechange
	end
	if (bump.fusescale ~= nil)
		local s = bump.fusescale
		if bump.fuse < s.fuseunder
			local frac = FU/s.fuseunder
			local scalefrac = ease[s.func](FU - (frac*bump.fuse), s.startscale, s.destscale, s.backparam)
			P_SetScale(bump, abs(scalefrac), false)
		end
	end
	if (bump.followthis and bump.followthis.valid)
		local me = bump.followthis
		local offset = bump.offsets or BLANKOFFSET
		if bump.followrelative and not (bump.reloffsets)
			bump.reloffsets = {x = bump.x - me.x, y = bump.y - me.y, z = bump.z - me.z}
		end
		local reloff = bump.reloffsets or BLANKOFFSET
		local angoff = BLANKOFFSET
		if bump.followwithangles and bump.followdisp ~= nil
			local vec = SphereToCartesian(bump.angle, bump.rollangle)
			angoff = {x = FixedMul(bump.followdisp, vec.x), t = FixedMul(bump.followdisp, vec.y), z = FixedMul(bump.followdisp, vec.z)}
		end
		
		P_MoveOrigin(bump,
			me.x + offset.x + reloff.x + angoff.x,
			me.y + offset.y + reloff.y + angoff.y,
			me.z + offset.z + reloff.z + angoff.z
		)
		if (P_MobjFlip(me) == -1)
			bump.z = me.z + me.height - bump.height
			bump.eflags = $|MFE_VERTICALFLIP
		else
			bump.eflags = $ &~MFE_VERTICALFLIP
		end
	end
	if (bump.gravitymul ~= nil)
		local frac = bump.gravitymul - FU
		bump.momz = $ + FixedMul(P_GetMobjGravity(bump), frac)
	end
	if (bump.squishme)
		local xscale = bump.basexscale or FU
		local yscale = bump.baseyscale or FU
		local momz = bump.momz
		
		if abs(momz) >= FixedMul(bump.squishstart, bump.scale)
			local mom = FixedDiv(abs(momz), bump.scale) - bump.squishstart
			mom = $ / 50
			mom = -min($, FU*4/5)
			xscale = $ + mom
			yscale = $ - (mom*9/10)
		end
		bump.spritexscale = xscale
		bump.spriteyscale = yscale
	end
	if (bump.bounceme)
		if P_IsObjectOnGround(bump) and bump.lastmomz ~= nil
			bump.momz = -FixedMul(bump.lastmomz, bump.bouncemul or FU * 3/4)
		end
		
		bump.lastmomz = bump.momz
	end
	if (bump.fusespritescale ~= nil)
		local data = bump.fusespritescale
		local x = data.x
		local y = data.y
		if x ~= nil and bump.fuse < x.fuseunder
			local frac = FU / x.fuseunder
			bump.spritexscale = ease[x.func](FU - (frac*bump.fuse), x.startscale, x.destscale, x.backparam)
		end
		if y ~= nil and bump.fuse < y.fuseunder
			local frac = FU / y.fuseunder
			bump.spriteyscale = ease[y.func](FU - (frac*bump.fuse), y.startscale, y.destscale, y.backparam)
		end
	end
	
	-- lol
	if CV.rotations.value
		bump.rollangle = $ + (bump.random or 0)
	end
	
	if bump.sixseveneffect
		local frame = (bump.frame & FF_FRAMEMASK)
		if bump.fuse <= 20
		and frame ~= 40
			bump.alpha = $ - (FU/20)
			bump.momx = $ * 9/10
			bump.momy = $ * 9/10
			if (frame == 34)
				bump.spriteyscale = ease.outquad(FU - ((FU/20)*bump.fuse), FU, 0)
			end
		elseif frame == 40
			local frac = FU - FixedDiv(bump.fuse*FU, 12*FU)
			bump.alpha = ease.inoutsine(frac, FU, 0)
			bump.spritexscale = ease.inoutquad(frac, FU, FU*5/2)
			bump.spriteyscale = bump.spritexscale
			if CV.rotations.value
				bump.rollangle = $ + ANG2*2
			end
		end
		return
	end
	
	if bump.nothink then return end -- ...?
	
	if bump.startfuse ~= nil
	and bump.fuse == bump.startfuse * 3/8
		bump.destscale = 0
		bump.scalespeed = FixedDiv(bump.scale, bump.fuse*FU)
	end
	
	if not (bump.flags & MF_NOGRAVITY)
		bump.momz = $ + P_GetMobjGravity(bump)
	end
	bump.lifetime = (bump.lifetime ~= nil and $+1 or 0)
	
	if bump.shoemode
		bump.angle = $ + ANG15
	end
	if bump.sweat
		local squish = 0
		if bump.lifetime & 1 then --nothing
		else
			if (bump.lifetime/2) & 1
				squish = FU/4
			else
				squish = -FU/4
			end
		end
		bump.spritexscale = FU + squish
		bump.spriteyscale = FU - squish
	end
end,MT_SOAP_WALLBUMP)

addHook("MobjThinker",function(spark)
	if not (spark and spark.valid) then return end
	local me = spark.target
	if not (me and me.valid) then return end
	
	if not P_IsObjectOnGround(me)
	and not (spark.dontdelete)
		spark.target = nil
		return
	end
	
	if (spark.flags & MF_NOTHINK or me.flags & MF_NOTHINK) then return true; end
	
	P_MoveOrigin(spark, me.x,me.y,me.z)
	spark.angle = spark.adjust_angle
	--spark.flags2 = $^^MF2_DONTDRAW
end,MT_SOAP_SPARK)

addHook("MobjThinker",function(mo)
	if not (mo.target and mo.target.valid)
	or not (mo.target.health)
	or not (mo.target.soap_stunned)
		P_RemoveMobj(mo)
		return
	end
	
	if CV.rotations.value
		mo.rollangle = $ + ANG10
	end
	mo.timealive = $ + 10*FU
	mo.extravalue1 = $ + 23*FU
	local org = mo.target
	local angle = FixedAngle(mo.ang*mo.movecount + mo.timealive)
	local angle2 = FixedAngle(mo.ang*mo.movecount + mo.extravalue1)
	P_MoveOrigin(mo,
		org.x + P_ReturnThrustX(nil,angle,org.radius),
		org.y + P_ReturnThrustY(nil,angle,org.radius),
		org.z + org.height + 10*org.scale + FixedMul(5 * sin(angle2),org.scale)
	)
	mo.destscale = org.scale
	mo.scalespeed = mo.destscale
	
	if mo.hitlag_t
	and mo.target.soap_stunned < 10
		mo.alpha = (FU/10) * mo.target.soap_stunned
	else
		mo.alpha = FU
	end
end,MT_SOAP_STUNNED)

local damagecolors = {
	SKINCOLOR_WHITE,
	SKINCOLOR_RED,
	SKINCOLOR_MAGENTA,
	SKINCOLOR_YELLOW,
	SKINCOLOR_SAPPHIRE
}
local super_damagecolors = {
	SKINCOLOR_JET,
	SKINCOLOR_RED,
	SKINCOLOR_ORANGE,
	SKINCOLOR_YELLOW,
	SKINCOLOR_SAPPHIRE
}

local RED_OFFSET = 16*FU
local RED_STAROFFSET = 8*FU
local STAR_DRAG = FU*99/100
local function TryVFXStars(v)
	if Soap_IsCompGamemode() then return end
	if v.sentstars then return end
	v.sentstars = true

	local colorlist = (v.soap_supervfx) and super_damagecolors or damagecolors
	local recievervalid = false
	local originalamps
	if (v.origin and v.origin.valid and v.origin.player and (v.origin.skin == SOAP_SKIN or v.origin.skin == TAKIS_SKIN))
	and (v.origin ~= v.target)
		recievervalid = true
	end
	if recievervalid
		originalamps = v.origin.soap_totalamps or 0
		if v.origin.soap_amps == nil
			v.origin.soap_amps = 0
			v.origin.soap_totalamps = 0
			v.origin.soap_amplevel = 0
		end
	end
	
	/*
	if (recievervalid and originalamps > 0 and originalamps % 10 == 0)
		v.origin.soap_amplevel = min($ + 1, 6)
	end
	*/
	
	for i = 1, (v.extrastars) and 10 or 5
		local star = P_SpawnMobjFromMobj(v,
			Soap_RandomFixedRange(-RED_STAROFFSET, RED_STAROFFSET),
			Soap_RandomFixedRange(-RED_STAROFFSET, RED_STAROFFSET),
			Soap_RandomFixedRange(-RED_STAROFFSET, RED_STAROFFSET) + 40*FU,
			MT_SOAP_FREEZEGFX
		)
		star.state = S_SOAP_HITM_STAR
		star.soap_newvfx = true
		star.color = colorlist[P_RandomRange(1, #colorlist)]
		star.scale = $ * 2
		star.spritexscale = v.spritexscale / 4
		star.spriteyscale = star.spritexscale
		local ha,va = R_PointTo3DAngles(v.x,v.y,v.z, star.x,star.y,star.z)
		P_3DThrust(star, ha,va, P_RandomRange(12,20)*FU)
		star.vfx_roll = FixedAngle(P_RandomRange(-28,28)*FU)
		star.flags = $ &~(MF_NOGRAVITY|MF_NOCLIP)
		star.momx = $ + v.vfx_mom[1]
		star.momy = $ + v.vfx_mom[2]
		star.momz = $ + v.vfx_mom[3] * 3/4
		if recievervalid
			star.type = MT_SOAP_AMP
			
			star.tracer = v.origin
			if not star.tracer.soap_amps
				star.tracer.soap_startingamps = star.tracer.soap_lifetimeamps or 0
			end
			
			star.tracer.soap_amps = $ + 1
			star.tracer.soap_totalamps = $ + 1
			if star.tracer.soap_totalamps % 10 == 0
				star.tracer.soap_amplevel = min($ + 1, 14)
			end
			
			star.ticker = 0
			local off = (i * 3) --+ max(star.tracer.soap_amps - i, 0)*3
			star.wait = (v.extrastars and 22 or 12) + (off)
			star.tics = $ + off
			star.extended = v.extrastars
			star.awardrings = v.soap_supervfx or (star.tracer.player.powers[pw_invulnerability])
		else
			star.tics = $ + P_RandomRange(0,TR)
		end
		star.renderflags = $|RF_FULLBRIGHT|RF_NOCOLORMAPS
	end
	
	local wave = P_SpawnMobjFromMobj(v,0,0,0,MT_PARTICLE)
	wave.spritexscale = v.spritexscale * 3/4
	wave.spriteyscale = wave.spritexscale
	wave.state = S_SOAP_HITM_SHCKW
end

local function NewVFXThink(v)
	if (v.state == S_SOAP_HITM_RSPRK)
		if (v.tics == 1)
			TryVFXStars(v)
		elseif (v.tracer and v.tracer.valid or v.target and v.target.valid)
		and not (v.nosparks)
			local mobj = v.target or v.tracer
			if not mobj.hitlag
				if v.extended
					TryVFXStars(v)
				end
				v.tracer = nil
				v.target = nil
				v.tics = $ - 1
			end
			
			v.anim_duration = $ + 1
			v.tics = $ + 1
			v.extended = true
			
			if (leveltime % 7 == 0)
			and not Soap_IsCompGamemode()
			--and (v and v.valid and v.tracer and v.tracer.valid)
				/*
				local shck = P_SpawnMobjFromMobj(v, 0,0,0, MT_PARTICLE)
				shck.state = (P_RandomChance(FU/6) and S_SOAP_HITM_FSHK0 or S_SOAP_HITM_SHK0) + P_RandomRange(0,2)
				shck.spritexscale = v.spritexscale + Soap_RandomFixedSigned() / 4
				shck.spriteyscale = shck.spritexscale
				shck.renderflags = $|RF_FULLBRIGHT|RF_NOCOLORMAPS|RF_ALWAYSONTOP
				shck.color = v.color
				shck.colorized = v.colorized
				shck.rollangle = P_RandomChance(FU/2) and ANGLE_90 or 0
				*/
				v.distmul = ($ or FU) + FU
				Soap_ImpactVFX(v.target or v, v.tracer or v, v.distmul,v.scalemul, false, true, v.dmgt)
			end
		end
	end
	if (v.state == S_SOAP_HITM_STAR)
		if CV.rotations.value
			v.rollangle = $ + v.vfx_roll
		end
		
		--v.momx = FixedMul($, STAR_DRAG)
		--v.momy = FixedMul($, STAR_DRAG)
		v.momz = FixedMul($, STAR_DRAG)
		
		if not P_TryMove(v, v.x + v.momx, v.y + v.momy, true)
			P_BounceMove(v)
		end
		if ((v.z + v.momz <= v.floorz)
		or (v.z + 16*v.spritexscale + v.momx >= v.ceilingz))
		and not (v.extravalue1)
			v.momz = -$
			if (v.type ~= MT_SOAP_AMP)
				if v.tics <= states[S_SOAP_HITM_STAR].tics
					v.extravalue1 = 1
					v.flags = $|MF_NOCLIPHEIGHT
				else
					v.momz = $ * 97/100
				end
			end
		end
		
		P_ZMovement(v)
		v.momz = $ + P_GetMobjGravity(v)
		
		v.tics = $ - 1
		if v.tics == 0
			P_RemoveMobj(v)
		elseif v.tics == TR/4
			v.destscale = 0
			v.scalespeed = FixedDiv(v.scale, v.tics*FU)
		end
		return true
	end

	if v.vfx_tospawn
		if v.vfx_delays[v.vfx_tospawn] > 0
			v.vfx_delays[v.vfx_tospawn] = $ - 1
			return
		end
		
		local blue = P_SpawnMobjFromMobj(v,
			Soap_RandomFixedRange(-RED_OFFSET, RED_OFFSET),
			Soap_RandomFixedRange(-RED_OFFSET, RED_OFFSET),
			Soap_RandomFixedRange(-RED_OFFSET, RED_OFFSET),
			MT_PARTICLE
		)
		blue.state = S_SOAP_HITM_BSPRK
		blue.spritexscale = (v.spritexscale * 6/5) + P_RandomFixed()/2
		blue.spriteyscale = blue.spritexscale
		blue.renderflags = $|(P_RandomChance(FU/2) and RF_HORIZONTALFLIP or 0)
		v.vfx_tospawn = $ - 1
	elseif (v.state == S_INVISIBLE)
		P_RemoveMobj(v)
		return
	end
end

--lol
local function FreezeInHitlag(mo)
	-- this is handled here because i cant be bothered to make a new mobj
	-- only really meant for the hitmark vfx
	if mo.soap_newvfx
		return NewVFXThink(mo)
	end
	
	local me = mo.tracer
	if not (me and me.valid and me.health)
		P_RemoveMobj(mo)
		return
	end
	local p = me.player
	local soap
	if p and p.valid
		soap = p.soaptable
	end
	
	local eat = false
	if (mo.state == S_SOAP_NWF_WIND)
	or (mo.state == S_SOAP_NWF_WIND_FAST)
	or (mo.state == S_TAKIS_SLINGFX)
		if mo.boostaura
			if (mo.frame & FF_FRAMEMASK) >= D
				mo.frame = A|($ &~FF_FRAMEMASK)
			end
		end
		
		local ang = R_PointToAngle2(0,0,me.momx,me.momy)
		if R_PointToDist2(0,0, me.momx,me.momy) < me.scale
			ang = p.drawangle
		end
		if (mo.state == S_TAKIS_SLINGFX)
			ang = (mo.firstangle or 0) + ANGLE_90
		end
		
		mo.dispoffset = me.dispoffset - 1
		mo.angle = ang
		if (mo.frame & FF_PAPERSPRITE)
		or (mo.renderflags & RF_PAPERSPRITE)
			mo.angle = $ - ANGLE_90
		end
		mo.destscale = me.scale
		mo.scalespeed = mo.destscale
		mo.color = me.color
		mo.pitch,mo.roll = me.pitch,me.roll
		
		P_MoveOrigin(mo,
			me.x + P_ReturnThrustX(nil,ang,mo.dist),
			me.y + P_ReturnThrustY(nil,ang,mo.dist),
			me.z + (mo.zoffset or 0)
		)
		
		if mo.zcorrect
			if (soap.gravflip == -1)
				mo.z = me.z + me.height - mo.height - (mo.zoffset or 0)
				mo.eflags = $|MFE_VERTICALFLIP
			else
				mo.eflags = $ &~MFE_VERTICALFLIP
			end
		end
		eat = true
	end
	if me.hitlag
		return true
	end
	if eat then return end
	
	if mo.ghosttype
		P_MoveOrigin(mo,
			me.x + mo.xoffset,
			me.y + mo.yoffset,
			me.z + (mo.zoffset or 0)
		)
		mo.zoffset = $ + FixedMul(mo.zchange, mo.scale)
		if (soap.gravflip == -1)
			mo.z = me.z + me.height - mo.height - (mo.zoffset or 0)
			mo.eflags = $|MFE_VERTICALFLIP
		else
			mo.eflags = $ &~MFE_VERTICALFLIP
		end
		
		if mo.fuse <= 6
			/*
			local tics = 7 - mo.fuse
			mo.spritexscale = $ - (FU/16) * tics
			mo.spriteyscale = $ + (FU/11) * tics
			*/
			mo.alpha = P_Lerp(FixedDiv(7 - mo.fuse, 6), FU, 0)
		end
		eat = true
	end
	if eat then return end
	
	if mo.ninjadive
		local mypos = Vec3.Add(mo.anchor, mo.offset)
		mypos:ToMobjPos(mo, true, false)
		
		local mul = FU
		local hc = mo.angles.hc
		local vc = mo.angles.vc
		if mo.offsetspeed >= 10*me.scale
			mul = $ + FixedDiv(mo.offsetspeed - 10*me.scale, 10*me.scale)
		elseif mo.offsetspeed <= 5*me.scale
			mul = FixedDiv(mo.offsetspeed, 5*me.scale)
		end
		
		mo.angles.h = $ + FixedAngle(FixedMul(hc, mul))
		mo.angles.v = $ + FixedAngle(FixedMul(vc, mul))
		mo.angle = mo.angles.h
		mo.offset = $ + mo.offsetmom
		mo.offset = $ + mo.offsetparentmom
		
		--mo.offsetmom = (Vec3.SphereToCartesian(mo.angles.h, mo.angles.v) * mo.offsetspeed)
		mo.offsetmom = Vec3.Mul(
			Vec3.SphereToCartesian(mo.angles.h, mo.angles.v),
			mo.offsetspeed
		)
		mo.offsetspeed = FixedMul($, mo.movefactor)
		--mo.offsetparentmom = mo.offsetparentmom * mo.movefactor
		mo.offsetparentmom = Vec3.Mul($, mo.movefactor)
		
		local fade = mo.tics
		if mo.fadewithfuse
			fade = mo.fuse
		end
		if mo.fadeat and fade < mo.fadeat
			mo.alpha = $ - (FU/mo.fadeat)
		end
		if mo.shrinkat and mo.tics == mo.shrinkat
			mo.destscale = 0
			mo.scalespeed = FixedDiv(mo.scale, mo.tics*FU)
		end
		
		eat = true
	end
	if eat then return end
	
	if not (mo.nofxadjust)
		P_MoveOrigin(mo, me.x,me.y,me.z)
		if (P_MobjFlip(me) == -1)
			mo.z = me.z + me.height - mo.height
			mo.eflags = $|MFE_VERTICALFLIP
		else
			mo.eflags = $ &~MFE_VERTICALFLIP
		end
	end
end
addHook("MobjThinker",FreezeInHitlag,MT_SOAP_FREEZEGFX)

local dust_mul = FU*19/22
addHook("MobjThinker",function(mo)
	if not mo.extravalue1
		mo.tics = $ + P_RandomKey(7)
		mo.extravalue1 = 1
	end
	mo.momx,mo.momy,mo.momz = FixedMul($1,dust_mul),FixedMul($2,dust_mul),FixedMul($3,dust_mul)
end,MT_SOAP_DUST)

addHook("MobjThinker",function(rock)
	if not (rock and rock.valid) then return end
	if rock.soap_flingcooldown == nil
		rock.soap_flingcooldown = 0
	end
	
	if rock.soap_flingcooldown
		rock.takis_flingme = false
		rock.soap_flingcooldown = $ - 1
	else
		rock.takis_flingme = true
	end
end,MT_ROLLOUTROCK)

local function Vec3_Lerp(frac, start, dest)
	local final = Vec3.New(start.x, start.y, start.z)
	final.x = $ + FixedMul((dest.x - start.x), frac)
	final.y = $ + FixedMul((dest.y - start.y), frac)
	final.z = $ + FixedMul((dest.z - start.z), frac)
	return final
end

local function QubicBezier(frac, start, ctrl1,ctrl2, dest)
	local line1 = Vec3_Lerp(frac, start, ctrl1)
	local line2 = Vec3_Lerp(frac, ctrl1, ctrl2)
	local line3 = Vec3_Lerp(frac, ctrl2, dest)
	local cubic = Vec3_Lerp(frac, line1, line2)
	return Vec3_Lerp(frac, cubic, line3)
end

local amp_tics = 44
local amp_longtics = 58
local amp_frac = (FU / amp_tics)
local amp_longfrac = (FU / amp_longtics)
local amp_drag = FU * 6/7
local amp_dist = 1200 * FU
local ease_inexpo = ease.inexpo
local ease_inquad = ease.inquad
addHook("MobjThinker",function(amp)
	if amp.wait
		amp.wait = $ - 1
		if FreezeInHitlag(amp) then return true end
		return
	end
	local me = amp.tracer
	if not (me and me.valid) then P_RemoveMobj(amp); return end
	local p = me.player

	if (displayplayer ~= p)
		amp.alpha = P_Lerp(FU/2, $, 0)
		amp.renderflags = $ &~RF_ALWAYSONTOP
	else
		amp.renderflags = $|RF_ALWAYSONTOP
		amp.alpha = FU
	end
	
	if me.hitlag or me.flags & MF_NOTHINK
		return true
	end
	
	if not amp.init
		amp.init = true
		amp.flags = $|MF_NOCLIP|MF_NOCLIPHEIGHT|MF_NOGRAVITY
		amp.startx = amp.x
		amp.starty = amp.y
		amp.startz = amp.z
		amp.startscale = amp.spritexscale
		amp.startmobjscale = amp.scale
		amp.soap_newvfx = false
		amp.tics = -1
		amp.fuse = -1
		amp.lerpang = nil
		amp.zoff = 150*sin(FixedAngle(360 * P_RandomFixed()))
		amp.extradist_ctrl1 = Soap_RandomFixedRange(-20*FU, 20*FU)
		amp.extradist_ctrl2 = Soap_RandomFixedRange(-40*FU, 70*FU)
		
		amp.momx = $ * 2
		amp.momy = $ * 2
		amp.momz = $ * 2
		--amp.blendmode = AST_ADD
	end
	amp.ticker = $ + 1
	
	amp.momx = FixedMul($, amp_drag)
	amp.momy = FixedMul($, amp_drag)
	amp.momz = FixedMul($, amp_drag)
	amp.startx = $ + amp.momx
	amp.starty = $ + amp.momy
	amp.startz = $ + amp.momz
	
	local mytics = (amp.extended and amp_longtics or amp_tics)
	local myfrac = (amp.extended and amp_longfrac or amp_frac)
	
	local frac = ease_inquad(min(myfrac * amp.ticker, FU), 0,FU)
	local ang = R_PointToAngle2(amp.startx,amp.starty, me.x,me.y)
	local organg = ang
	local asign = (AngleFixed(ang) > 180*FU and 1 or -1)
	ang = $ + ANGLE_90*asign
	if amp.lerpang == nil
		amp.lerpang = ang
	else
		amp.lerpang = P_Lerp(FU/2, $, ang)
		ang = amp.lerpang
	end
	
	local dist = R_PointToDist2(amp.startx,amp.starty, me.x,me.y)
	dist = max(128 * me.scale, $*3/2)
	
	local thirddist = dist/3
	local sidedist = 150*FU + thirddist + amp.extradist_ctrl1
	local bouncedist = 128*FU + thirddist + amp.extradist_ctrl2
	local halfheight = me.height/2
	
	local start = Vec3.New(amp.startx, amp.starty, amp.startz)
	local dest = Vec3.New(me.x, me.y, me.z + halfheight)
	local ctrl1 = Vec3.New((start.x/2) + (dest.x/2), (start.y/2) + (dest.y/2), (start.z/2) + (dest.z/2))
	ctrl1.x = $ + P_ReturnThrustX(ang, sidedist)
	ctrl1.y = $ + P_ReturnThrustY(ang, sidedist)
	
	ctrl1.z = $ + amp.zoff
	ctrl1.z = $ + (dest.z - start.z)
	
	local ctrl2 = Vec3.New(me.x, me.y, me.z - halfheight)
	ctrl2.x = $ + P_ReturnThrustX(organg, bouncedist)
	ctrl2.y = $ + P_ReturnThrustY(organg, bouncedist)
	ctrl2.z = $ + dist / 8
	
	/*
	for i = 0,64
		local frac = FixedDiv(i*FU, 64*FU)
		local pos = QubicBezier(frac, start,ctrl1,ctrl2,dest)
		local t = P_SpawnMobj(pos.x,pos.y,pos.z, MT_THOK)
		t.scale = $ / 6
		t.blendmode = AST_ADD
		t.fuse = -1
		t.tics = 2
		t.renderflags = $|RF_ALWAYSONTOP
	end
	local t = P_SpawnMobj(ctrl1.x, ctrl1.y, ctrl1.z, MT_THOK)
	t.scale = $ / 2
	t.blendmode = AST_ADD
	t.fuse = -1
	t.tics = 2
	t.color = SKINCOLOR_RED
	t.renderflags = $|RF_ALWAYSONTOP
	
	local t = P_SpawnMobj(ctrl2.x, ctrl2.y, ctrl2.z, MT_THOK)
	t.scale = $ / 2
	t.blendmode = AST_ADD
	t.fuse = -1
	t.tics = 2
	t.color = SKINCOLOR_RED
	t.renderflags = $|RF_ALWAYSONTOP
	*/
	
	local pos = QubicBezier(frac, start,ctrl1,ctrl2,dest)
	P_MoveOrigin(amp, pos.x, pos.y, pos.z)
	
	if CV.rotations.value
		amp.rollangle = $ + FixedAngle(ease_inexpo(frac, 0, 60*FU))
	end
	amp.scale = ease_inexpo(frac, amp.startmobjscale, me.scale)
	amp.spritexscale = ease_inexpo(frac, amp.startscale, me.scale / 20)
	amp.spriteyscale = amp.spritexscale
	
	if amp.ticker == mytics + 1
		if me.soap_lifetimeamps == nil then me.soap_lifetimeamps = 0 end
		if (me.soap_lifetimeamps % 4 == 0)
			if (amp.awardrings)
				me.player.rings = $ + 1
				S_StartSoundAtVolume(me, sfx_itemup, 255 * 4/5, p)
			else --if not Soap_IsCompGamemode()
				P_AddPlayerScore(me.player, 90)
			end
		end
		me.soap_lifetimeamps = $ + 1
		
		S_StartSound(me, sfx_sp_amp, p)
		me.soap_amps = $ - 1
		if me.soap_amps == 0
			me.soap_amplevel = max($, 0)
			local reallevel = me.soap_amplevel
			
			-- 14 is maximum combo count
			-- we only have 5 extra sounds
			me.soap_amplevel = min($ * 35/100, 4)
			if (reallevel >= 14)
				me.soap_amplevel = 5
			end
			
			S_StartSound(me, sfx_sp_ap0 + me.soap_amplevel, p)
			
			me.soap_amppayoutlevel = reallevel
			me.soap_amppayoutringmode = amp.awardrings
			me.soap_amppayout = ((me.soap_lifetimeamps - me.soap_startingamps) / 4)
			me.soap_amppayouttime = leveltime + TR * 3/2
			
			me.soap_amplevel = 0
			me.soap_totalamps = 0
		end
		P_RemoveMobj(amp)
	end
end,MT_SOAP_AMP)
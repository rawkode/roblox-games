--!strict

export type SessionLock = {
	JobId: string,
	AcquiredAt: number,
}

export type DataEnvelope = {
	Lock: SessionLock?,
	Data: any,
}

local SessionDataLogic = {
	SESSION_LOCK_TTL = 300, -- 5 minutes
}

function SessionDataLogic.UnwrapEnvelope(raw: any): (SessionLock?, any)
	if raw == nil then
		return nil, nil
	end

	if type(raw) == "table" and raw.Data ~= nil then
		local lock: SessionLock? = nil
		if
			type(raw.Lock) == "table"
			and type(raw.Lock.JobId) == "string"
			and type(raw.Lock.AcquiredAt) == "number"
		then
			lock = {
				JobId = raw.Lock.JobId,
				AcquiredAt = raw.Lock.AcquiredAt,
			}
		end
		return lock, raw.Data
	end

	-- Legacy unwrapped PlayerData format
	return nil, raw
end

function SessionDataLogic.IsLockActiveByOther(
	lock: any,
	jobId: string,
	nowTime: number,
	ttl: number?
): boolean
	if type(lock) ~= "table" then
		return false
	end
	if type(lock.JobId) ~= "string" or lock.JobId == "" or lock.JobId == jobId then
		return false
	end
	if type(lock.AcquiredAt) ~= "number" then
		return false
	end

	local maxAge = ttl or SessionDataLogic.SESSION_LOCK_TTL
	return (nowTime - lock.AcquiredAt) < maxAge
end

function SessionDataLogic.TryAcquireLock(
	raw: any,
	jobId: string,
	nowTime: number,
	ttl: number?
): ("acquired" | "locked", DataEnvelope?, any)
	local lock, existingData = SessionDataLogic.UnwrapEnvelope(raw)
	if SessionDataLogic.IsLockActiveByOther(lock, jobId, nowTime, ttl) then
		return "locked", nil, nil
	end

	local envelope: DataEnvelope = {
		Lock = {
			JobId = jobId,
			AcquiredAt = nowTime,
		},
		Data = existingData,
	}
	return "acquired", envelope, existingData
end

function SessionDataLogic.TransformSave(
	raw: any,
	newData: any,
	jobId: string,
	nowTime: number,
	releaseLock: boolean,
	ttl: number?
): (boolean, DataEnvelope?)
	local lock = SessionDataLogic.UnwrapEnvelope(raw)
	if SessionDataLogic.IsLockActiveByOther(lock, jobId, nowTime, ttl) then
		return false, nil
	end

	local envelope: DataEnvelope = {
		Lock = if releaseLock
			then nil
			else {
				JobId = jobId,
				AcquiredAt = nowTime,
			},
		Data = newData,
	}
	return true, envelope
end

function SessionDataLogic.TransformReleaseOnly(raw: any, jobId: string): (boolean, DataEnvelope?)
	local lock, existingData = SessionDataLogic.UnwrapEnvelope(raw)
	if not lock or lock.JobId ~= jobId then
		return false, nil
	end

	local envelope: DataEnvelope = {
		Lock = nil,
		Data = existingData,
	}
	return true, envelope
end

return SessionDataLogic

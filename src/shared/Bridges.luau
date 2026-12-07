--!strict

-- BridgeNet2 bridge names, shared so both realms spell them the same.
local Bridges = {
	-- client -> server { Pad: BasePart, Count: number }: the whole stack was dropped on a machine input or table.
	CarryDeposit = "CarryDeposit",
	-- client invoke { Pad: BasePart, Count: number } -> number granted, from a machine output.
	CarryPickup = "CarryPickup",
	-- client -> server (no payload): the stack was dropped to pick up another item; the server empties its budget.
	CarryDrop = "CarryDrop",
	-- server -> all clients { Plot: Model, CFrame: CFrame, Size: Vector3, Template: string? }: an unlock pad (its Base
	-- at CFrame/Size) was bought in that plot; Template is the model it cloned in, if any.
	UnlockBought = "UnlockBought",
	-- server -> client { Kind: "Music" | "SFX", Name: string, At: (Vector3 | BasePart)? }: play a Sound from SoundService.Music / .SFX.
	PlaySound = "PlaySound",
}

return table.freeze(Bridges)

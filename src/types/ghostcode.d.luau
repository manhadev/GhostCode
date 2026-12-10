export type AIMode = "api" | "local"

export type ProviderKind = "openai" | "anthropic" | "gemini" | "local"

export type ProviderDef = {
	id: string,
	name: string,
	kind: ProviderKind,
	base: string,
	requiresKey: boolean,
	models: { string },
}

export type SearchProviderDef = {
	id: string,
	name: string,
	requiresKey: boolean,
	endpoint: string,
	description: string,
}

export type SkillNode = {
	id: string,
	name: string,
	file: string,
	category: string,
	summary: string,
	links: { string },
	color: Color3,
	pos: Vector3,
}

export type TaskStatus = "pending" | "in_progress" | "done" | "failed"

export type AgentTask = {
	id: string,
	title: string,
	status: TaskStatus,
	note: string?,
}

export type ChatMessage = {
	role: "user" | "assistant",
	content: string,
	reasoning: string?,
	code: string?,
	output: string?,
	failed: boolean?,
	timestamp: number?,
}

export type ChatSession = {
	id: string,
	title: string,
	updatedAt: number,
	messages: { ChatMessage },
}

export type GhostConfig = {
	aiMode: AIMode,
	provider: string,
	model: string,
	apiKey: string,
	baseUrl: string,
	searchProvider: string,
	searchApiKey: string,
	searchEndpoint: string,
	temperature: number,
	maxSteps: number,
	autoRun: boolean,
	autonomy: boolean,
	showThinking: boolean,
	missionSteps: number,
	autoMissions: number,
}

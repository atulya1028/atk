export function isNewCriticalDetailedCompletion({
	newlyCompleted,
	surveyType,
	score,
	criticalValue
}) {
	return (
		newlyCompleted && surveyType === 'DETAILED' && Number.isFinite(score) && score >= criticalValue
	);
}

export function isNewCriticalEscalation({ newlyCompleted, score, criticalValue, selfHarmRisk }) {
	return (
		newlyCompleted && (selfHarmRisk === true || (Number.isFinite(score) && score >= criticalValue))
	);
}

export function formatCriticalAlertEmail({
	submissionId,
	surveyType,
	score,
	criticalValue,
	selfHarmRisk,
	completedAt,
	patientName,
	patientEmail
}) {
	const reason = selfHarmRisk
		? 'Affirmative self-harm response'
		: `Assessment score ${score} meets the critical threshold of ${criticalValue}`;

	return {
		subject: '[URGENT] Critical assessment requires clinician review',
		text: [
			'A completed assessment requires urgent clinical review.',
			'',
			`Reason: ${reason}`,
			`Submission ID: ${submissionId}`,
			`Survey stage: ${surveyType}`,
			`Score: ${score}`,
			`Completed at: ${completedAt}`,
			`Participant: ${patientName || 'Not provided'}`,
			`Participant email: ${patientEmail || 'Not provided'}`,
			'',
			"Review the submission in the Novtek ATK clinical portal and follow the organization's escalation protocol."
		].join('\n')
	};
}

function escapeHtml(value) {
	return value.replace(/[&<>"']/g, (character) => {
		const entities = {
			'&': '&amp;',
			'<': '&lt;',
			'>': '&gt;',
			'"': '&quot;',
			"'": '&#39;'
		};
		return entities[character];
	});
}

function htmlToText(value) {
	return value
		.replace(/<br\s*\/?>/gi, '\n')
		.replace(/<\/(?:p|div|li|h[1-6])\s*>/gi, '\n')
		.replace(/<[^>]*>/g, '')
		.replace(/&nbsp;/gi, ' ')
		.replace(/&amp;/gi, '&')
		.replace(/&lt;/gi, '<')
		.replace(/&gt;/gi, '>')
		.replace(/&quot;/gi, '"')
		.replace(/&#39;/gi, "'");
}

export function formatFollowUpEmail(template) {
	const body = template.body.trim();
	const containsHtml = /<\/?[a-z][^>]*>/i.test(body);

	return {
		subject: template.subject.trim(),
		text: containsHtml ? htmlToText(body).trim() : body,
		html: containsHtml ? body : `<div style="white-space: pre-wrap">${escapeHtml(body)}</div>`
	};
}

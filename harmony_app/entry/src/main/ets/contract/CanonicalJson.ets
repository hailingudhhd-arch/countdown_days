import { CountdownEventJson, CountdownMilestone } from './ContractModels';

function jsonString(value: string): string {
  return JSON.stringify(value);
}

function canonicalMilestone(milestone: CountdownMilestone): string {
  // Keys are sorted lexicographically: label, targetAt.
  return '{' +
    '"label":' + jsonString(milestone.label) + ',' +
    '"targetAt":' + jsonString(milestone.targetAt) +
    '}';
}

/**
 * Produces the same canonical JSON bytes as Flutter's CountdownStoreCodec:
 * every object key sorted, compact separators, UTF-8.
 * Event keys are emitted in lexical order without relying on JS object order.
 */
export function canonicalEvent(event: CountdownEventJson): string {
  const fields: string[] = [];
  fields.push('"allDay":' + (event.allDay ? 'true' : 'false'));
  fields.push('"colorValue":' + event.colorValue.toString());
  if (event.coverImagePath !== undefined) {
    fields.push('"coverImagePath":' + jsonString(event.coverImagePath));
  }
  fields.push('"createdAt":' + jsonString(event.createdAt));
  fields.push('"emoji":' + jsonString(event.emoji));
  fields.push('"id":' + jsonString(event.id));
  fields.push('"isPinned":' + (event.isPinned ? 'true' : 'false'));
  if (event.milestones !== undefined) {
    const milestones = event.milestones.map((item: CountdownMilestone) => canonicalMilestone(item)).join(',');
    fields.push('"milestones":[' + milestones + ']');
  }
  if (event.note !== undefined) {
    fields.push('"note":' + jsonString(event.note));
  }
  fields.push('"repeatRule":' + jsonString(event.repeatRule));
  if (event.soundName !== undefined) {
    fields.push('"soundName":' + jsonString(event.soundName));
  }
  if (event.soundPath !== undefined) {
    fields.push('"soundPath":' + jsonString(event.soundPath));
  }
  if (event.startAt !== undefined) {
    fields.push('"startAt":' + jsonString(event.startAt));
  }
  fields.push('"targetAt":' + jsonString(event.targetAt));
  fields.push('"title":' + jsonString(event.title));
  return '{' + fields.join(',') + '}';
}

export function canonicalEvents(events: CountdownEventJson[]): string {
  return '[' + events.map((event: CountdownEventJson) => canonicalEvent(event)).join(',') + ']';
}

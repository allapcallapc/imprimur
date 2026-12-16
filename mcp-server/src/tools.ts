import type { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { z } from 'zod';

import { ImprimurApiError, type Frame, type FrameChanges, type ImprimurClient, type Unit } from './client.js';

const MM_PER_UNIT: Record<Unit, number> = { in: 25.4, cm: 10 };

const toMm = (value: number, unit: Unit): number => value * MM_PER_UNIT[unit];
const round = (value: number): number => Math.round(value * 100) / 100;
const fromMm = (mm: number, unit: Unit): number => round(mm / MM_PER_UNIT[unit]);

/**
 * A frame as tools show it: lengths in the frame's own unit (the one its
 * size was entered in), so "8 x 10 in" reads as 8 and 10, not 203.2/254 mm.
 * x/y are the frame's top-left corner, measured from its set's top-left
 * corner; null when the frame isn't in a set. openingWidth/openingHeight
 * are the photo opening (the window the photo shows through, inside the mat
 * if any, centred), null when not known. photoAssignedAt says when the
 * frame's current photo was assigned (null: no photo); photoCropped,
 * whether its crop was chosen in the app (false: centred, not zoomed).
 * blackAndWhite is the frame's own choice (null: as its set).
 */
export function describeFrame(frame: Frame) {
  return {
    id: frame.id,
    name: frame.name,
    unit: frame.unit,
    width: fromMm(frame.widthMm, frame.unit),
    height: fromMm(frame.heightMm, frame.unit),
    setId: frame.setId,
    x: frame.xMm === null ? null : fromMm(frame.xMm, frame.unit),
    y: frame.yMm === null ? null : fromMm(frame.yMm, frame.unit),
    openingWidth: frame.openingWidthMm == null ? null : fromMm(frame.openingWidthMm, frame.unit),
    openingHeight: frame.openingHeightMm == null ? null : fromMm(frame.openingHeightMm, frame.unit),
    photoAssignedAt: frame.photoAssignedAt ?? null,
    photoCropped: frame.photoCrop != null,
    blackAndWhite: frame.blackAndWhite ?? null,
  };
}

function textResult(data: unknown): CallToolResult {
  return { content: [{ type: 'text', text: JSON.stringify(data, null, 2) }] };
}

function errorResult(error: unknown): CallToolResult {
  const message = error instanceof ImprimurApiError ? `${error.message} (HTTP ${error.status})` : String(error);
  return { content: [{ type: 'text', text: message }], isError: true };
}

/** Runs a tool body, turning any error into a tool error result. */
async function run(body: () => Promise<unknown>): Promise<CallToolResult> {
  try {
    return textResult(await body());
  } catch (error) {
    return errorResult(error);
  }
}

const id = (what: string) => z.number().int().positive().describe(`The ${what}'s id.`);
const name = (example: string) => z.string().min(1).max(100).describe(`Name, e.g. "${example}".`);
const unit = z.enum(['in', 'cm']);
const setBlackAndWhite = z
  .boolean()
  .describe('true: its frames\' photos are black and white unless a frame says otherwise; false: colour.');
const frameBlackAndWhite = z
  .boolean()
  .nullable()
  .describe('true: the photo is black and white; false: colour; null: as its set (colour without a set).');
const length = (what: string) => z.number().positive().describe(`${what}, in \`unit\`.`);
const position = (what: string) =>
  z.number().min(0).describe(`${what} of the frame's top-left corner from the set's top-left corner, in \`unit\`.`);

/**
 * Registers every Imprimur tool on `server`, backed by `client` (a thin REST
 * wrapper around the Cloudflare Worker backend - see client.ts). Mirrors
 * lib/services/frame_service.dart's surface.
 */
export function registerImprimurTools(server: McpServer, client: ImprimurClient): void {
  // --- Sets -----------------------------------------------------------------

  server.registerTool(
    'list_sets',
    {
      title: 'List sets',
      description:
        'Lists every set (a group of picture frames hung together on one wall) with its frames and their layout, ' +
        'plus the frames that are not in any set. Frame lengths are in each frame\'s own unit; x/y place a frame\'s ' +
        'top-left corner relative to its set\'s top-left corner.',
      annotations: { readOnlyHint: true },
    },
    async () =>
      run(async () => {
        const [sets, frames] = await Promise.all([client.listSets(), client.listFrames()]);
        return {
          sets: sets.map((set) => ({
            ...set,
            blackAndWhite: set.blackAndWhite ?? false,
            frames: frames.filter((f) => f.setId === set.id).map(describeFrame),
          })),
          framesWithoutSet: frames.filter((f) => f.setId === null).map(describeFrame),
        };
      }),
  );

  server.registerTool(
    'add_set',
    {
      title: 'Add set',
      description:
        'Creates a new, empty set of frames (e.g. one gallery wall), in colour unless blackAndWhite is true. ' +
        'Returns it with its new id.',
      inputSchema: { name: name('Living room wall'), blackAndWhite: setBlackAndWhite.optional() },
    },
    async ({ name, blackAndWhite }) => run(() => client.addSet(name, blackAndWhite)),
  );

  // Kept for clients that know it: update_set does this and more.
  server.registerTool(
    'rename_set',
    {
      title: 'Rename set',
      description: 'Renames a set (update_set can also change its black-and-white default).',
      inputSchema: { setId: id('set'), name: name('Living room wall') },
    },
    async ({ setId, name }) => run(() => client.updateSet(setId, { name })),
  );

  server.registerTool(
    'update_set',
    {
      title: 'Update set',
      description:
        'Renames a set and/or changes whether its frames\' photos are black and white by default (a frame can ' +
        'override it: see update_frame). Only the fields given change.',
      inputSchema: {
        setId: id('set'),
        name: name('Living room wall').optional(),
        blackAndWhite: setBlackAndWhite.optional(),
      },
    },
    async ({ setId, name, blackAndWhite }) =>
      run(() =>
        client.updateSet(setId, {
          ...(name === undefined ? {} : { name }),
          ...(blackAndWhite === undefined ? {} : { blackAndWhite }),
        }),
      ),
  );

  server.registerTool(
    'delete_set',
    {
      title: 'Delete set',
      description: 'Deletes a set. Its frames are kept, without a set (and without a position).',
      inputSchema: { setId: id('set') },
      annotations: { destructiveHint: true },
    },
    async ({ setId }) =>
      run(async () => {
        await client.deleteSet(setId);
        return { deleted: setId };
      }),
  );

  // --- Frames ---------------------------------------------------------------

  server.registerTool(
    'list_frames',
    {
      title: 'List frames',
      description:
        'Lists every picture frame, sorted by name, with its size (its nominal size: the print it takes behind ' +
        'the glass, e.g. 8 × 10 in for an "8 × 10" frame - not the outside of its moulding) and unit, its set ' +
        '(setId, or null), its position in that set, and when its current photo was assigned (photoAssignedAt, ' +
        'null: no photo).',
      annotations: { readOnlyHint: true },
    },
    async () => run(async () => (await client.listFrames()).map(describeFrame)),
  );

  server.registerTool(
    'add_frame',
    {
      title: 'Add frame',
      description:
        'Adds a picture frame with its size (its nominal size: the print it takes behind the glass, e.g. ' +
        '8 × 10 in for an "8 × 10" frame - not the outside of its moulding), and optionally its photo opening ' +
        '(the window the photo shows through, inside the mat if any; centred, at most the frame\'s size). Give ' +
        'setId to hang it in a set: without x/y it is placed to the right of the set\'s other frames. Returns ' +
        'the frame with its new id.',
      inputSchema: {
        name: name('Dog portrait'),
        width: length('Width of the frame: its nominal size, the print it takes (not the moulding)'),
        height: length('Height of the frame: its nominal size, the print it takes (not the moulding)'),
        unit: unit.describe('Unit of all lengths: "in" (inches) or "cm". The frame keeps it for display.'),
        openingWidth: length('Width of the photo opening (give it with openingHeight)').optional(),
        openingHeight: length('Height of the photo opening (give it with openingWidth)').optional(),
        setId: id('set to hang the frame in').optional(),
        x: position('Horizontal position').optional(),
        y: position('Vertical position').optional(),
        blackAndWhite: frameBlackAndWhite.optional(),
      },
    },
    async ({ name, width, height, unit, openingWidth, openingHeight, setId, x, y, blackAndWhite }) =>
      run(async () => {
        if ((openingWidth === undefined) !== (openingHeight === undefined)) {
          throw new Error('openingWidth and openingHeight go together.');
        }
        const positioned = x !== undefined || y !== undefined;
        if (positioned && setId === undefined) {
          throw new Error('x/y need a setId: only frames in a set have a position.');
        }
        const placed = setId !== undefined && positioned;
        const frame = await client.addFrame({
          name,
          widthMm: toMm(width, unit),
          heightMm: toMm(height, unit),
          unit,
          setId: setId ?? null,
          ...(placed ? { xMm: toMm(x ?? 0, unit), yMm: toMm(y ?? 0, unit) } : {}),
          ...(openingWidth !== undefined && openingHeight !== undefined
            ? { openingWidthMm: toMm(openingWidth, unit), openingHeightMm: toMm(openingHeight, unit) }
            : {}),
          ...(blackAndWhite === undefined ? {} : { blackAndWhite }),
        });
        return describeFrame(frame);
      }),
  );

  server.registerTool(
    'update_frame',
    {
      title: 'Update frame',
      description:
        'Changes a frame: rename it, resize it, set or clear its photo opening (openingWidth + openingHeight ' +
        'together, or both null), change its unit, move it inside its set (x/y), hang it in another set (setId, ' +
        'placed automatically unless x/y are given), take it out of its set (setId: null) or choose black and ' +
        'white or colour for its photo (blackAndWhite; null: as its set). Only the fields given ' +
        'change. Lengths are in `unit`, or in the frame\'s current unit when `unit` is omitted.',
      inputSchema: {
        frameId: id('frame'),
        name: name('Dog portrait').optional(),
        width: length('Width of the frame: its nominal size, the print it takes (not the moulding)').optional(),
        height: length('Height of the frame: its nominal size, the print it takes (not the moulding)').optional(),
        unit: unit
          .optional()
          .describe('Unit of all lengths, and the unit the frame is shown in from now on.'),
        openingWidth: length('Width of the photo opening').nullable().optional().describe('Width of the photo opening, or null (with openingHeight) to clear it.'),
        openingHeight: length('Height of the photo opening').nullable().optional().describe('Height of the photo opening, or null (with openingWidth) to clear it.'),
        setId: id('set to hang the frame in').nullable().optional().describe('A set id, or null to take the frame out of its set.'),
        x: position('Horizontal position').optional(),
        y: position('Vertical position').optional(),
        blackAndWhite: frameBlackAndWhite.optional(),
      },
    },
    async ({ frameId, name, width, height, unit, openingWidth, openingHeight, setId, x, y, blackAndWhite }) =>
      run(async () => {
        if ((openingWidth === undefined) !== (openingHeight === undefined) || (openingWidth === null) !== (openingHeight === null)) {
          throw new Error('openingWidth and openingHeight go together: both numbers, or both null.');
        }
        const usesLengths = [width, height, x, y, openingWidth, openingHeight].some((v) => v !== undefined && v !== null);
        let lengthUnit: Unit = unit ?? 'in';
        if (usesLengths && unit === undefined) {
          const current = (await client.listFrames()).find((f) => f.id === frameId);
          if (!current) throw new Error(`Frame ${frameId} does not exist.`);
          lengthUnit = current.unit;
        }
        const changes: FrameChanges = {};
        if (name !== undefined) changes.name = name;
        if (unit !== undefined) changes.unit = unit;
        if (width !== undefined) changes.widthMm = toMm(width, lengthUnit);
        if (height !== undefined) changes.heightMm = toMm(height, lengthUnit);
        if (setId !== undefined) changes.setId = setId;
        if (x !== undefined) changes.xMm = toMm(x, lengthUnit);
        if (y !== undefined) changes.yMm = toMm(y, lengthUnit);
        if (blackAndWhite !== undefined) changes.blackAndWhite = blackAndWhite;
        if (openingWidth !== undefined) changes.openingWidthMm = openingWidth === null ? null : toMm(openingWidth, lengthUnit);
        if (openingHeight !== undefined) changes.openingHeightMm = openingHeight === null ? null : toMm(openingHeight, lengthUnit);
        return describeFrame(await client.updateFrame(frameId, changes));
      }),
  );

  server.registerTool(
    'delete_frame',
    {
      title: 'Delete frame',
      description: 'Deletes a frame for good.',
      inputSchema: { frameId: id('frame') },
      annotations: { destructiveHint: true },
    },
    async ({ frameId }) =>
      run(async () => {
        await client.deleteFrame(frameId);
        return { deleted: frameId };
      }),
  );

  // --- Photos ---------------------------------------------------------------
  // Photos are assigned in the app (it uploads the image from the phone);
  // here they can be seen (photoAssignedAt), taken out, and their history
  // read and put back. Past photos are deleted for good only in the app.

  server.registerTool(
    'remove_frame_photo',
    {
      title: 'Remove frame photo',
      description:
        'Takes the photo out of a frame, into the frame\'s photo history (it can be put back with put_back_photo). ' +
        'Returns the frame.',
      inputSchema: { frameId: id('frame') },
    },
    async ({ frameId }) => run(async () => describeFrame(await client.removeFramePhoto(frameId))),
  );

  server.registerTool(
    'list_photo_history',
    {
      title: 'List photo history',
      description:
        'Lists the photos a frame held before its current one (give frameId), or that the frames now in a set ' +
        'held (give setId), most recently removed first: each with its id, its frame (id and name), when it was ' +
        'put in the frame and taken out (assignedAt/removedAt, ISO 8601 UTC), and whether it was cropped. A ' +
        'frame\'s current photo isn\'t listed: it\'s the frame\'s photoAssignedAt (see list_frames). Together ' +
        'they say what was in each frame on a given date. History starts when the feature shipped (December ' +
        '2026): photos replaced before that were not kept.',
      inputSchema: {
        frameId: id('frame').optional(),
        setId: id('set').optional(),
      },
      annotations: { readOnlyHint: true },
    },
    async ({ frameId, setId }) =>
      run(async () => {
        if ((frameId === undefined) === (setId === undefined)) {
          throw new Error('Give either frameId or setId.');
        }
        const [entries, frames] = await Promise.all([
          client.listPhotoHistory(frameId !== undefined ? { frameId } : { setId: setId! }),
          client.listFrames(),
        ]);
        const names = new Map(frames.map((f) => [f.id, f.name]));
        return entries.map((entry) => ({
          id: entry.id,
          frameId: entry.frameId,
          frameName: names.get(entry.frameId) ?? null,
          assignedAt: entry.assignedAt,
          removedAt: entry.removedAt,
          cropped: entry.photoCrop !== null,
        }));
      }),
  );

  server.registerTool(
    'put_back_photo',
    {
      title: 'Put back photo',
      description:
        'Puts a past photo (an id from list_photo_history) back in its frame, cropped as it was. The frame\'s ' +
        'current photo, if any, moves into the history, so nothing is lost. Returns the frame.',
      inputSchema: { historyId: id('photo history entry') },
    },
    async ({ historyId }) => run(async () => describeFrame(await client.putBackPhoto(historyId))),
  );
}

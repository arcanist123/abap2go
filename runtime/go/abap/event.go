package abap

import (
	"slices"
	"unsafe"
)

// Events of compiled code (docs/aot_for_abap.md, "Events"). The generated code has a function for each event, which walks the
// lists of its handlers with an EventCall and calls each handler by its number. The handlers FOR one object are in a list that the
// object holds, so that they go with it; those FOR ALL INSTANCES and those of a static event are in lists of the session.

var (
	errHandlerInitial = &RuntimeError{Name: "SET_HANDLER_HOBJ_NULL", Text: "the reference to the handler object of SET HANDLER is initial"}
	errSenderInitial  = &RuntimeError{Name: "SET_HANDLER_FOR_NULL", Text: "the reference behind FOR of SET HANDLER is initial"}
)

// Handlers is a list of registered handlers, in the order in which an event calls them.
type Handlers struct {
	entries []registration
	last    int64
}

// registration is a registered handler. Its order grows along the list and is never given again, so that a running EventCall
// knows its place in a list that changes; only the first place of the list, order 0, is filled again once it is free.
type registration struct {
	order   int64
	object  unsafe.Pointer // the handler object, nil for a static method
	handler int32
	of      int32 // the class behind FOR EVENT ... OF
}

// SetHandler registers the handler with its object in the list, or with on false deregisters it, and gives sy-subrc: 4 for one
// that is registered already, 8 for one that is not registered. The object is the first parameter, as it is checked before the
// one behind FOR, which has the list.
func SetHandler(object unsafe.Pointer, l *Handlers, handler, of int32, on bool) int32 {
	at := slices.IndexFunc(l.entries, func(r registration) bool { return r.handler == handler && r.object == object })
	switch {
	case at >= 0 && on:
		return 4
	case at >= 0:
		l.entries = slices.Delete(l.entries, at, at+1)
		return 0
	case !on:
		return 8
	}
	r := registration{object: object, handler: handler, of: of}
	if len(l.entries) == 0 || l.entries[0].order != 0 {
		l.entries = slices.Insert(l.entries, 0, r)
		return 0
	}
	l.last++
	r.order = l.last
	l.entries = append(l.entries, r)
	return 0
}

// ObjectHandlers are the handlers FOR one object, a list for each event that has had one, by the number of the event.
type ObjectHandlers struct {
	event int32
	list  Handlers
	next  *ObjectHandlers
}

// Of is the list of the event, nil where it never had a handler.
func (o *ObjectHandlers) Of(event int32) *Handlers {
	for ; o != nil; o = o.next {
		if o.event == event {
			return &o.list
		}
	}
	return nil
}

// HandlersOf is the list of the event for the object that holds place, a new one where there is none.
func HandlersOf(place **ObjectHandlers, event int32) *Handlers {
	if l := (*place).Of(event); l != nil {
		return l
	}
	*place = &ObjectHandlers{event: event, next: *place}
	return &(*place).list
}

// Handler is the object r points at as a handler: SET_HANDLER_HOBJ_NULL for the initial reference.
func (r ObjectOf[T]) Handler() unsafe.Pointer {
	if r.P == nil {
		panic(errHandlerInitial)
	}
	return unsafe.Pointer(r.P)
}

// Sender is the object r points at as the one behind FOR: SET_HANDLER_FOR_NULL for the initial reference.
func (r ObjectOf[T]) Sender() *T {
	if r.P == nil {
		panic(errSenderInitial)
	}
	return r.P
}

// Level is a list of handlers that an object of one class calls: the list at List of the session's lists of the event, in it
// only the handlers FOR EVENT ... OF one of the classes Of, all of them where Of is nil.
type Level struct {
	List int
	Of   []int32
}

// EventCall is a running RAISE EVENT. Handlers can be registered and deregistered while it runs, also by a RAISE EVENT in one of
// its handlers.
type EventCall struct {
	// Handler is the number of the handler to call.
	Handler int32

	object unsafe.Pointer
	all    []Handlers
	levels []Level
	list   *Handlers
	of     []int32
	order  int64 // of the handler called last, -1 in front of the first one
	at     int   // where it was in the list
	more   bool  // whether another one was behind it when it was called
}

// RaiseEvent starts RAISE EVENT: first the handlers FOR the sender, own, then the lists that levels names in all.
func RaiseEvent(own *Handlers, all []Handlers, levels []Level) EventCall {
	return EventCall{all: all, levels: levels, list: own, order: -1, more: own != nil}
}

// Next goes to the next handler, false behind the last one.
func (r *EventCall) Next() bool {
	for {
		if r.more && r.find() {
			return true
		}
		if len(r.levels) == 0 {
			r.more = false
			return false
		}
		level := &r.levels[0]
		r.levels = r.levels[1:]
		r.list, r.of, r.order, r.at, r.more = &r.all[level.List], level.Of, -1, 0, true
	}
}

// find is the next handler of the list, false if it has none.
func (r *EventCall) find() bool {
	entries := r.list.entries
	at := min(r.at, len(entries))
	for at > 0 && entries[at-1].order > r.order {
		at--
	}
	for at < len(entries) && (entries[at].order <= r.order || !r.takes(&entries[at])) {
		at++
	}
	if at == len(entries) {
		return false
	}
	e := &entries[at]
	r.Handler, r.object, r.order, r.at = e.handler, e.object, e.order, at
	// a handler that the last one registers is not called any more
	for at++; at < len(entries) && !r.takes(&entries[at]); at++ {
	}
	r.more = at < len(entries)
	return true
}

func (r *EventCall) takes(e *registration) bool { return r.of == nil || slices.Contains(r.of, e.of) }

// HandlerAs is the object of the handler to call.
func HandlerAs[T any](r *EventCall) ObjectOf[T] { return ObjectOf[T]{(*T)(r.object)} }

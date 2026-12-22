import Foundation
import EventKit

// Simple MCP server implementation
@main
struct CalendarMCPServer {
    static func main() async {
        let server = Server()
        await server.run()
    }
}

class Server {
    private let eventStore = EKEventStore()
    private var messageCodec = StdioMessageCodec()
    
    init() {
        setbuf(stdout, nil)
        setbuf(stderr, nil)
    }
    
    func run() async {
        let fd = FileHandle.standardInput.fileDescriptor
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }

        while true {
            let bytesRead = Darwin.read(fd, buffer, bufferSize)
            guard bytesRead > 0 else { break }

            let data = Data(bytes: buffer, count: bytesRead)
            messageCodec.append(data)
            while let messageData = messageCodec.nextMessage() {
                await handleMessageData(messageData)
            }
        }
    }
    
    private func handleMessageData(_ data: Data) async {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            sendError(id: nil, code: -32700, message: "Parse error")
            return
        }
        
        guard let method = json["method"] as? String else { return }
        let id = json["id"]
        
        switch method {
        case "initialize":
            guard let id else {
                sendError(id: nil, code: -32600, message: "Invalid Request: initialize requires id")
                return
            }
            let response: [String: Any] = [
                "jsonrpc": "2.0",
                "id": id,
                "result": [
                    "protocolVersion": "2025-03-26",
                    "capabilities": [
                        "tools": [:]
                    ],
                    "serverInfo": [
                        "name": "calendar-mcp",
                        "version": "1.0.0"
                    ]
                ]
            ]
            sendJSON(response)
            
        case "notifications/initialized":
            // No response needed
            log("Client initialized")
            
        case "tools/list":
            guard let id else {
                sendError(id: nil, code: -32600, message: "Invalid Request: tools/list requires id")
                return
            }
            let response: [String: Any] = [
                "jsonrpc": "2.0",
                "id": id,
                "result": [
                    "tools": [
                        [
                            "name": "calendar_list_events",
                            "description": "List calendar events within a date range",
                            "inputSchema": [
                                "type": "object",
                                "properties": [
                                    "startDate": ["type": "string", "description": "Start date (YYYY-MM-DD)"],
                                    "endDate": ["type": "string", "description": "End date (YYYY-MM-DD)"]
                                ],
                                "required": ["startDate", "endDate"]
                            ]
                        ],
                        [
                            "name": "calendar_list_calendars",
                            "description": "List all available calendars",
                            "inputSchema": [
                                "type": "object",
                                "properties": [:],
                                "required": []
                            ]
                        ],
                        [
                            "name": "calendar_create_event",
                            "description": "Create a new calendar event",
                            "inputSchema": [
                                "type": "object",
                                "properties": [
                                    "title": ["type": "string", "description": "Event title"],
                                    "startDate": ["type": "string", "description": "Start date and time (YYYY-MM-DD HH:MM or YYYY-MM-DD)"],
                                    "endDate": ["type": "string", "description": "End date and time (YYYY-MM-DD HH:MM or YYYY-MM-DD)"],
                                    "calendarId": ["type": "string", "description": "Calendar identifier (optional, uses default if not specified)"],
                                    "location": ["type": "string", "description": "Event location (optional)"],
                                    "notes": ["type": "string", "description": "Event notes/description (optional)"],
                                    "allDay": ["type": "boolean", "description": "Whether this is an all-day event (optional, default: false)"],
                                    "recurrenceFrequency": ["type": "string", "description": "Recurrence frequency: daily, weekly, monthly, yearly (optional)"],
                                    "recurrenceInterval": ["type": "integer", "description": "Repeat every N intervals (optional, default: 1)"],
                                    "recurrenceEndDate": ["type": "string", "description": "End date for recurrence (YYYY-MM-DD, optional)"],
                                    "recurrenceCount": ["type": "integer", "description": "Maximum number of occurrences (optional)"],
                                    "recurrenceWeekdays": ["type": "array", "items": ["type": "string"], "description": "Days of week for weekly/monthly recurrence: sunday, monday, tuesday, wednesday, thursday, friday, saturday (optional)"],
                                    "recurrenceDaysOfMonth": ["type": "array", "items": ["type": "integer"], "description": "Days of month for monthly/yearly recurrence (1-31, optional)"],
                                    "recurrenceMonths": ["type": "array", "items": ["type": "integer"], "description": "Months for yearly recurrence (1-12, optional)"]
                                ],
                                "required": ["title", "startDate", "endDate"]
                            ]
                        ],
                        [
                            "name": "calendar_get_event",
                            "description": "Get detailed information about a specific event",
                            "inputSchema": [
                                "type": "object",
                                "properties": [
                                    "eventId": ["type": "string", "description": "Event identifier"]
                                ],
                                "required": ["eventId"]
                            ]
                        ],
                        [
                            "name": "calendar_update_event",
                            "description": "Update an existing calendar event. For a repeating event, say which occurrence with occurrenceDate, or use span 'series' for all of them.",
                            "inputSchema": [
                                "type": "object",
                                "properties": [
                                    "eventId": ["type": "string", "description": "Event identifier"],
                                    "title": ["type": "string", "description": "Event title (optional)"],
                                    "startDate": ["type": "string", "description": "Start date and time (YYYY-MM-DD HH:MM or YYYY-MM-DD, optional)"],
                                    "endDate": ["type": "string", "description": "End date and time (YYYY-MM-DD HH:MM or YYYY-MM-DD, optional)"],
                                    "location": ["type": "string", "description": "Event location (optional)"],
                                    "notes": ["type": "string", "description": "Event notes/description (optional)"],
                                    "allDay": ["type": "boolean", "description": "Whether this is an all-day event (optional)"],
                                    "recurrenceFrequency": ["type": "string", "description": "Recurrence frequency: daily, weekly, monthly, yearly (optional)"],
                                    "recurrenceInterval": ["type": "integer", "description": "Repeat every N intervals (optional, default: 1)"],
                                    "recurrenceEndDate": ["type": "string", "description": "End date for recurrence (YYYY-MM-DD, optional)"],
                                    "recurrenceCount": ["type": "integer", "description": "Maximum number of occurrences (optional)"],
                                    "recurrenceWeekdays": ["type": "array", "items": ["type": "string"], "description": "Days of week for weekly/monthly recurrence: sunday, monday, tuesday, wednesday, thursday, friday, saturday (optional)"],
                                    "recurrenceDaysOfMonth": ["type": "array", "items": ["type": "integer"], "description": "Days of month for monthly/yearly recurrence (1-31, optional)"],
                                    "recurrenceMonths": ["type": "array", "items": ["type": "integer"], "description": "Months for yearly recurrence (1-12, optional)"],
                                    "occurrenceDate": ["type": "string", "description": "Which occurrence of a repeating event: its current start date (YYYY-MM-DD, or YYYY-MM-DD HH:MM if there are several that day). Required for repeating events unless span is 'series'."],
                                    "span": ["type": "string", "enum": ["this", "future", "series"], "description": "For repeating events: this occurrence only (default), this and all future ones, or the whole series"]
                                ],
                                "required": ["eventId"]
                            ]
                        ],
                        [
                            "name": "calendar_delete_event",
                            "description": "Delete a calendar event. For a repeating event, say which occurrence with occurrenceDate, or use span 'series' to delete all of them.",
                            "inputSchema": [
                                "type": "object",
                                "properties": [
                                    "eventId": ["type": "string", "description": "Event identifier"],
                                    "occurrenceDate": ["type": "string", "description": "Which occurrence of a repeating event: its current start date (YYYY-MM-DD, or YYYY-MM-DD HH:MM if there are several that day). Required for repeating events unless span is 'series'."],
                                    "span": ["type": "string", "enum": ["this", "future", "series"], "description": "For repeating events: this occurrence only (default), this and all future ones, or the whole series"]
                                ],
                                "required": ["eventId"]
                            ]
                        ],
                        [
                            "name": "calendar_search_events",
                            "description": "Search for events by title or content",
                            "inputSchema": [
                                "type": "object",
                                "properties": [
                                    "query": ["type": "string", "description": "Search query to match against event titles and notes"],
                                    "startDate": ["type": "string", "description": "Start date for search range (YYYY-MM-DD, optional)"],
                                    "endDate": ["type": "string", "description": "End date for search range (YYYY-MM-DD, optional)"],
                                    "calendarId": ["type": "string", "description": "Calendar identifier to search within (optional)"]
                                ],
                                "required": ["query"]
                            ]
                        ]
                    ]
                ]
            ]
            sendJSON(response)
            
        case "tools/call":
            guard let id else {
                sendError(id: nil, code: -32600, message: "Invalid Request: tools/call requires id")
                return
            }
            if let params = json["params"] as? [String: Any],
               let toolName = params["name"] as? String {
                
                let arguments = params["arguments"] as? [String: Any] ?? [:]
                let result: String
                
                switch toolName {
                case "calendar_list_events":
                    result = await callListEvents(arguments)
                case "calendar_list_calendars":
                    result = await callListCalendars(arguments)
                case "calendar_create_event":
                    result = await callCreateEvent(arguments)
                case "calendar_get_event":
                    result = await callGetEvent(arguments)
                case "calendar_update_event":
                    result = await callUpdateEvent(arguments)
                case "calendar_delete_event":
                    result = await callDeleteEvent(arguments)
                case "calendar_search_events":
                    result = await callSearchEvents(arguments)
                default:
                    sendError(id: id, code: -32601, message: "Tool not found")
                    return
                }
                
                let response: [String: Any] = [
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": [
                        "content": [["type": "text", "text": result]]
                    ]
                ]
                sendJSON(response)
            } else {
                sendError(id: id, code: -32602, message: "Invalid params")
            }
            
        default:
            sendError(id: id, code: -32601, message: "Method not found")
        }
    }
    
    private func callListEvents(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        guard let startDateStr = arguments["startDate"] as? String,
              let endDateStr = arguments["endDate"] as? String else {
            return "Missing required date parameters"
        }
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        
        guard let startDate = formatter.date(from: startDateStr),
              let endDate = formatter.date(from: endDateStr) else {
            return "Invalid date format. Use YYYY-MM-DD"
        }
        
        // Fix edge case: when start and end dates are the same, extend end date to end of day
        let adjustedEndDate: Date
        if Calendar.current.isDate(startDate, inSameDayAs: endDate) {
            // Set end date to 23:59:59 of the same day to include all events
            adjustedEndDate = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: endDate) ?? endDate
        } else {
            adjustedEndDate = endDate
        }
        
        let calendars = eventStore.calendars(for: .event)
        let predicate = eventStore.predicateForEvents(withStart: startDate, end: adjustedEndDate, calendars: calendars)
        let events = eventStore.events(matching: predicate)
        
        if events.isEmpty {
            return "No events found in the specified date range"
        }
        
        var result = "Found \(events.count) event(s):\n\n"
        for event in events.sorted(by: { $0.startDate < $1.startDate }) {
            result += "• \(event.title ?? "Untitled")\n"
            result += "  ID: \(event.eventIdentifier ?? "unknown")\n"
            result += "  Start: \(formatDate(event.startDate))\n"
            result += "  End: \(formatDate(event.endDate))\n"
            result += occurrenceLine(event)
            if let location = event.location {
                result += "  Location: \(location)\n"
            }
            result += "\n"
        }
        
        return result
    }
    
    private func checkCalendarAccess() async -> String? {
        let status = EKEventStore.authorizationStatus(for: .event)
        
        if !hasCalendarAccess(status) {
            if status == .notDetermined {
                let granted = await requestAccess()
                if !granted {
                    return "Calendar access denied. Please grant permission in System Settings."
                }
            } else {
                return "Calendar access denied. Please grant permission in System Settings."
            }
        }
        
        return nil
    }
    
    private func hasCalendarAccess(_ status: EKAuthorizationStatus) -> Bool {
        if #available(macOS 14.0, *) {
            return status == .fullAccess || status == .writeOnly || status == .authorized
        }
        
        return status == .authorized
    }
    
    private func callListCalendars(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        let calendars = eventStore.calendars(for: .event)
        
        if calendars.isEmpty {
            return "No calendars found"
        }
        
        var result = "Found \(calendars.count) calendar(s):\n\n"
        for calendar in calendars.sorted(by: { $0.title < $1.title }) {
            result += "• \(calendar.title)\n"
            result += "  ID: \(calendar.calendarIdentifier)\n"
            result += "  Type: \(calendarTypeDescription(calendar.type))\n"
            result += "  Source: \(calendar.source.title)\n"
            if let color = calendar.cgColor {
                result += "  Color: \(colorDescription(color))\n"
            }
            result += "  Allows Events: \(calendar.allowsContentModifications ? "Yes" : "No")\n"
            result += "\n"
        }
        
        return result
    }
    
    private func calendarTypeDescription(_ type: EKCalendarType) -> String {
        switch type {
        case .local:
            return "Local"
        case .calDAV:
            return "CalDAV"
        case .exchange:
            return "Exchange"
        case .subscription:
            return "Subscription"
        case .birthday:
            return "Birthday"
        @unknown default:
            return "Unknown"
        }
    }
    
    private func colorDescription(_ cgColor: CGColor) -> String {
        guard let components = cgColor.components, components.count >= 3 else {
            return "Unknown"
        }
        let red = Int(components[0] * 255)
        let green = Int(components[1] * 255)
        let blue = Int(components[2] * 255)
        return "RGB(\(red), \(green), \(blue))"
    }
    
    private func createRecurrenceRule(from arguments: [String: Any]) -> EKRecurrenceRule? {
        guard let frequencyString = arguments["recurrenceFrequency"] as? String else {
            return nil
        }
        
        let frequency: EKRecurrenceFrequency
        switch frequencyString.lowercased() {
        case "daily":
            frequency = .daily
        case "weekly":
            frequency = .weekly
        case "monthly":
            frequency = .monthly
        case "yearly":
            frequency = .yearly
        default:
            return nil
        }
        
        let interval = arguments["recurrenceInterval"] as? Int ?? 1
        
        // Parse end condition
        let recurrenceEnd: EKRecurrenceEnd?
        if let endDateStr = arguments["recurrenceEndDate"] as? String {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            if let endDate = formatter.date(from: endDateStr) {
                recurrenceEnd = EKRecurrenceEnd(end: endDate)
            } else {
                return nil // Invalid end date format
            }
        } else if let count = arguments["recurrenceCount"] as? Int {
            recurrenceEnd = EKRecurrenceEnd(occurrenceCount: count)
        } else {
            recurrenceEnd = nil // No end condition
        }
        
        // Parse days of the week
        var daysOfTheWeek: [EKRecurrenceDayOfWeek] = []
        if let weekdayStrings = arguments["recurrenceWeekdays"] as? [String] {
            for weekdayString in weekdayStrings {
                if let dayOfWeek = parseDayOfWeek(weekdayString) {
                    daysOfTheWeek.append(EKRecurrenceDayOfWeek(dayOfWeek))
                }
            }
        }
        
        // Parse days of the month
        var daysOfTheMonth: [NSNumber] = []
        if let days = arguments["recurrenceDaysOfMonth"] as? [Int] {
            daysOfTheMonth = days.compactMap { day in
                guard day >= 1 && day <= 31 else { return nil }
                return NSNumber(value: day)
            }
        }
        
        // Parse months of the year
        var monthsOfTheYear: [NSNumber] = []
        if let months = arguments["recurrenceMonths"] as? [Int] {
            monthsOfTheYear = months.compactMap { month in
                guard month >= 1 && month <= 12 else { return nil }
                return NSNumber(value: month)
            }
        }
        
        return EKRecurrenceRule(
            recurrenceWith: frequency,
            interval: interval,
            daysOfTheWeek: daysOfTheWeek.isEmpty ? nil : daysOfTheWeek,
            daysOfTheMonth: daysOfTheMonth.isEmpty ? nil : daysOfTheMonth,
            monthsOfTheYear: monthsOfTheYear.isEmpty ? nil : monthsOfTheYear,
            weeksOfTheYear: nil, // Not supported in this implementation
            daysOfTheYear: nil,  // Not supported in this implementation
            setPositions: nil,   // Not supported in this implementation
            end: recurrenceEnd
        )
    }
    
    private func parseDayOfWeek(_ dayString: String) -> EKWeekday? {
        switch dayString.lowercased() {
        case "sunday":
            return .sunday
        case "monday":
            return .monday
        case "tuesday":
            return .tuesday
        case "wednesday":
            return .wednesday
        case "thursday":
            return .thursday
        case "friday":
            return .friday
        case "saturday":
            return .saturday
        default:
            return nil
        }
    }
    
    private func callCreateEvent(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        guard let title = arguments["title"] as? String,
              let startDateStr = arguments["startDate"] as? String,
              let endDateStr = arguments["endDate"] as? String else {
            return "Missing required parameters: title, startDate, endDate"
        }
        
        let allDay = arguments["allDay"] as? Bool ?? false
        let location = arguments["location"] as? String
        let notes = arguments["notes"] as? String
        let calendarId = arguments["calendarId"] as? String
        
        // Parse dates
        guard let startDate = parseDateTime(startDateStr, allDay: allDay, isEndDate: false),
              let endDate = parseDateTime(endDateStr, allDay: allDay, isEndDate: true) else {
            return "Invalid date format. Use YYYY-MM-DD for all-day events or YYYY-MM-DD HH:MM for timed events"
        }
        
        if startDate >= endDate {
            return "Start date must be before end date"
        }
        
        // Find calendar
        let targetCalendar: EKCalendar
        if let calendarId = calendarId {
            guard let calendar = eventStore.calendar(withIdentifier: calendarId) else {
                return "Calendar with ID '\(calendarId)' not found"
            }
            if !calendar.allowsContentModifications {
                return "Calendar '\(calendar.title)' does not allow modifications"
            }
            targetCalendar = calendar
        } else {
            // Use default calendar
            guard let defaultCalendar = eventStore.defaultCalendarForNewEvents else {
                return "No default calendar available"
            }
            targetCalendar = defaultCalendar
        }
        
        // Create event
        let event = EKEvent(eventStore: eventStore)
        event.title = title
        event.startDate = startDate
        event.endDate = endDate
        event.isAllDay = allDay
        event.calendar = targetCalendar
        
        if let location = location {
            event.location = location
        }
        
        if let notes = notes {
            event.notes = notes
        }
        
        // Add recurrence rule if specified
        if let recurrenceRule = createRecurrenceRule(from: arguments) {
            event.recurrenceRules = [recurrenceRule]
        }
        
        // Save event
        do {
            try eventStore.save(event, span: .thisEvent)
            let recurrenceInfo = event.recurrenceRules?.isEmpty == false ? " (recurring)" : ""
            return "Event '\(title)' created successfully in calendar '\(targetCalendar.title)'\(recurrenceInfo)\nEvent ID: \(event.eventIdentifier ?? "unknown")"
        } catch {
            return "Failed to create event: \(error.localizedDescription)"
        }
    }
    
    private func parseDateTime(_ dateString: String, allDay: Bool, isEndDate: Bool = false) -> Date? {
        let dateFormatter = DateFormatter()
        
        if allDay {
            // For all-day events, use date only format
            dateFormatter.dateFormat = "yyyy-MM-dd"
            return dateFormatter.date(from: dateString)
        } else {
            // Try with time format first
            dateFormatter.dateFormat = "yyyy-MM-dd HH:mm"
            if let date = dateFormatter.date(from: dateString) {
                return date
            }
            
            // Fall back to date only format; for timed events infer day boundary.
            dateFormatter.dateFormat = "yyyy-MM-dd"
            guard let date = dateFormatter.date(from: dateString) else { return nil }
            if isEndDate {
                return Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: date)
            }
            return Calendar.current.date(bySettingHour: 0, minute: 0, second: 0, of: date)
        }
    }
    
    private func callGetEvent(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        guard let eventId = arguments["eventId"] as? String else {
            return "Missing required parameter: eventId"
        }
        
        guard let event = eventStore.event(withIdentifier: eventId) else {
            return "Event with ID '\(eventId)' not found"
        }
        
        var result = "Event Details:\n\n"
        result += "• Title: \(event.title ?? "Untitled")\n"
        result += "• Event ID: \(event.eventIdentifier ?? "unknown")\n"
        result += "• Start: \(formatDate(event.startDate))\n"
        result += "• End: \(formatDate(event.endDate))\n"
        result += "• All Day: \(event.isAllDay ? "Yes" : "No")\n"
        result += "• Calendar: \(event.calendar.title)\n"
        
        if let location = event.location, !location.isEmpty {
            result += "• Location: \(location)\n"
        }
        
        if let notes = event.notes, !notes.isEmpty {
            result += "• Notes: \(notes)\n"
        }
        
        if let url = event.url {
            result += "• URL: \(url.absoluteString)\n"
        }
        
        if event.hasRecurrenceRules, let rules = event.recurrenceRules {
            result += "• Recurring: Yes (\(rules.count) rule(s))\n"
            for rule in rules {
                result += "  - \(describeRecurrenceRule(rule))\n"
            }
        } else {
            result += "• Recurring: No\n"
        }
        
        if event.hasAlarms, let alarms = event.alarms {
            result += "• Alarms: \(alarms.count)\n"
            for alarm in alarms {
                if let date = alarm.absoluteDate {
                    result += "  - At \(formatDate(date))\n"
                } else {
                    let minutes = Int(alarm.relativeOffset / 60)
                    result += "  - \(minutes) minutes before\n"
                }
            }
        }
        
        if event.hasAttendees, let attendees = event.attendees {
            result += "• Attendees: \(attendees.count)\n"
            for attendee in attendees {
                let status = attendeeStatusDescription(attendee.participantStatus)
                result += "  - \(attendee.name ?? "Unknown") (\(status))\n"
            }
        }
        
        result += "• Created: \(event.creationDate.map(formatDate) ?? "Unknown")\n"
        result += "• Last Modified: \(event.lastModifiedDate.map(formatDate) ?? "Unknown")\n"
        
        return result
    }
    
    private func describeRecurrenceRule(_ rule: EKRecurrenceRule) -> String {
        let frequency: String
        switch rule.frequency {
        case .daily:
            frequency = "Daily"
        case .weekly:
            frequency = "Weekly"
        case .monthly:
            frequency = "Monthly"
        case .yearly:
            frequency = "Yearly"
        @unknown default:
            frequency = "Unknown"
        }
        
        let interval = rule.interval > 1 ? " every \(rule.interval)" : ""
        let end = rule.recurrenceEnd?.endDate.map { " until \(formatDate($0))" } ?? ""
        
        return "\(frequency)\(interval)\(end)"
    }
    
    private func attendeeStatusDescription(_ status: EKParticipantStatus) -> String {
        switch status {
        case .unknown:
            return "Unknown"
        case .pending:
            return "Pending"
        case .accepted:
            return "Accepted"
        case .declined:
            return "Declined"
        case .tentative:
            return "Tentative"
        case .delegated:
            return "Delegated"
        case .completed:
            return "Completed"
        case .inProcess:
            return "In Process"
        @unknown default:
            return "Unknown"
        }
    }
    
    private func occurrenceLine(_ event: EKEvent) -> String {
        guard event.hasRecurrenceRules || event.isDetached else { return "" }
        return "  Repeating: yes (occurrenceDate: \(RecurringEvents.format(event.startDate)))\n"
    }
    
    /// The event a change applies to, and how far the change reaches.
    private struct EventTarget {
        /// The occurrence the caller picked. New start and end times are relative to it.
        let occurrence: EKEvent
        /// The event to save or remove: the first of the series when the span is `.series`.
        let event: EKEvent
        let span: RecurrenceSpan
        let isRecurring: Bool
    }
    
    private enum TargetResult {
        case found(EventTarget)
        case failed(String)
    }
    
    private func findTarget(eventId: String, arguments: [String: Any]) -> TargetResult {
        var span = RecurrenceSpan.this
        if let value = arguments["span"] as? String {
            guard let parsed = RecurrenceSpan(rawValue: value.lowercased()) else {
                return .failed("Invalid span '\(value)'. Use this, future or series")
            }
            span = parsed
        }
        
        // For a repeating event this is always the first occurrence.
        let seriesId = RecurringEvents.seriesIdentifier(eventId)
        guard let first = eventStore.event(withIdentifier: seriesId) ?? eventStore.event(withIdentifier: eventId) else {
            return .failed("Event with ID '\(eventId)' not found")
        }
        let isRecurring = first.hasRecurrenceRules || first.isDetached
        
        var occurrence = first
        if let value = arguments["occurrenceDate"] as? String {
            guard let wanted = RecurringEvents.parseOccurrenceDate(value) else {
                return .failed("Invalid occurrenceDate. Use YYYY-MM-DD or YYYY-MM-DD HH:MM")
            }
            let dayStart = Calendar.current.startOfDay(for: wanted.date)
            guard let dayEnd = Calendar.current.date(byAdding: .day, value: 1, to: dayStart) else {
                return .failed("Invalid occurrenceDate")
            }
            let predicate = eventStore.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: [first.calendar])
            let sameSeries = eventStore.events(matching: predicate).filter {
                RecurringEvents.seriesIdentifier($0.eventIdentifier ?? "") == seriesId
            }
            let matches = RecurringEvents.matching(sameSeries.map { $0.startDate }, wanted: wanted.date, hasTime: wanted.hasTime)
            guard let index = matches.first else {
                return .failed("No occurrence of this event starts on \(value)")
            }
            if matches.count > 1 {
                return .failed("More than one occurrence starts on \(value). Use YYYY-MM-DD HH:MM")
            }
            occurrence = sameSeries[index]
        } else if seriesId != eventId, let changed = eventStore.event(withIdentifier: eventId) {
            // The ID of a changed occurrence already says which one is meant
            occurrence = changed
        } else if isRecurring && span != .series {
            return .failed("This is a repeating event. Give occurrenceDate to pick the occurrence, or set span to 'series' to change all of them")
        }
        
        let event = span == .series ? first : occurrence
        return .found(EventTarget(occurrence: occurrence, event: event, span: span, isRecurring: isRecurring))
    }
    
    private func callUpdateEvent(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        guard let eventId = arguments["eventId"] as? String else {
            return "Missing required parameter: eventId"
        }
        
        let target: EventTarget
        switch findTarget(eventId: eventId, arguments: arguments) {
        case .found(let found): target = found
        case .failed(let message): return message
        }
        let event = target.event
        
        // Check if calendar allows modifications
        if !event.calendar.allowsContentModifications {
            return "Calendar '\(event.calendar.title)' does not allow modifications"
        }
        
        var hasChanges = false
        
        // Update title if provided
        if let title = arguments["title"] as? String {
            event.title = title
            hasChanges = true
        }
        
        if target.isRecurring && target.span == .this && arguments["recurrenceFrequency"] != nil {
            return "Changing how an event repeats needs span 'future' or 'series'"
        }
        
        // For a whole series, new times are given for the chosen occurrence, so move the first one by the same amount
        let originalStart: Date = event.startDate
        let originalEnd: Date = event.endDate
        let chosenStart: Date = target.occurrence.startDate
        let chosenEnd: Date = target.occurrence.endDate
        
        // Update dates if provided
        if let startDateStr = arguments["startDate"] as? String {
            if let allDay = arguments["allDay"] as? Bool {
                event.isAllDay = allDay
                hasChanges = true
            }
            
            if let startDate = parseDateTime(startDateStr, allDay: event.isAllDay, isEndDate: false) {
                event.startDate = RecurringEvents.shift(originalStart, from: chosenStart, to: startDate)
                hasChanges = true
            } else {
                return "Invalid start date format. Use YYYY-MM-DD for all-day events or YYYY-MM-DD HH:MM for timed events"
            }
        }
        
        if let endDateStr = arguments["endDate"] as? String {
            if let endDate = parseDateTime(endDateStr, allDay: event.isAllDay, isEndDate: true) {
                event.endDate = RecurringEvents.shift(originalEnd, from: chosenEnd, to: endDate)
                hasChanges = true
            } else {
                return "Invalid end date format. Use YYYY-MM-DD for all-day events or YYYY-MM-DD HH:MM for timed events"
            }
        }
        
        // Validate date order
        if event.startDate >= event.endDate {
            return "Start date must be before end date"
        }
        
        // Update location if provided
        if let location = arguments["location"] as? String {
            event.location = location
            hasChanges = true
        }
        
        // Update notes if provided
        if let notes = arguments["notes"] as? String {
            event.notes = notes
            hasChanges = true
        }
        
        // Update all-day flag if provided (and dates weren't already updated)
        if arguments["startDate"] == nil, let allDay = arguments["allDay"] as? Bool {
            event.isAllDay = allDay
            hasChanges = true
        }
        
        // Update recurrence rule if provided
        if arguments["recurrenceFrequency"] != nil {
            if let recurrenceRule = createRecurrenceRule(from: arguments) {
                event.recurrenceRules = [recurrenceRule]
                hasChanges = true
            } else {
                return "Invalid recurrence parameters"
            }
        }
        
        if !hasChanges {
            return "No changes specified. Provide at least one field to update: title, startDate, endDate, location, notes, allDay, or recurrence parameters"
        }
        
        // Save changes
        do {
            try eventStore.save(event, span: target.isRecurring ? target.span.eventKitSpan : .thisEvent)
            return "Event '\(event.title ?? "Untitled")' updated successfully"
        } catch {
            return "Failed to update event: \(error.localizedDescription)"
        }
    }
    
    private func callDeleteEvent(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        guard let eventId = arguments["eventId"] as? String else {
            return "Missing required parameter: eventId"
        }
        
        let target: EventTarget
        switch findTarget(eventId: eventId, arguments: arguments) {
        case .found(let found): target = found
        case .failed(let message): return message
        }
        let event = target.event
        
        // Check if calendar allows modifications
        if !event.calendar.allowsContentModifications {
            return "Calendar '\(event.calendar.title)' does not allow modifications"
        }
        
        let eventTitle = event.title ?? "Untitled"
        
        // Delete event
        do {
            try eventStore.remove(event, span: target.isRecurring ? target.span.eventKitSpan : .thisEvent)
            return "Event '\(eventTitle)' deleted successfully"
        } catch {
            return "Failed to delete event: \(error.localizedDescription)"
        }
    }
    
    private func callSearchEvents(_ arguments: [String: Any]) async -> String {
        // Check calendar access
        if let accessError = await checkCalendarAccess() {
            return accessError
        }
        
        guard let query = arguments["query"] as? String else {
            return "Missing required parameter: query"
        }
        
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Search query cannot be empty"
        }
        
        // Parse optional date range
        let startDate: Date
        let endDate: Date
        
        if let startDateStr = arguments["startDate"] as? String,
           let endDateStr = arguments["endDate"] as? String {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            
            guard let parsedStartDate = formatter.date(from: startDateStr),
                  let parsedEndDate = formatter.date(from: endDateStr) else {
                return "Invalid date format. Use YYYY-MM-DD"
            }
            
            startDate = parsedStartDate
            endDate = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: parsedEndDate) ?? parsedEndDate
        } else {
            // Default to searching the past year and next year
            let calendar = Calendar.current
            startDate = calendar.date(byAdding: .year, value: -1, to: Date()) ?? Date()
            endDate = calendar.date(byAdding: .year, value: 1, to: Date()) ?? Date()
        }
        
        // Get calendars to search
        let calendarsToSearch: [EKCalendar]
        if let calendarId = arguments["calendarId"] as? String {
            guard let calendar = eventStore.calendar(withIdentifier: calendarId) else {
                return "Calendar with ID '\(calendarId)' not found"
            }
            calendarsToSearch = [calendar]
        } else {
            calendarsToSearch = eventStore.calendars(for: .event)
        }
        
        // Search for events
        let predicate = eventStore.predicateForEvents(withStart: startDate, end: endDate, calendars: calendarsToSearch)
        let allEvents = eventStore.events(matching: predicate)
        
        // Filter events by search query
        let queryLower = query.lowercased()
        let matchingEvents = allEvents.filter { event in
            let title = event.title?.lowercased() ?? ""
            let notes = event.notes?.lowercased() ?? ""
            let location = event.location?.lowercased() ?? ""
            
            return title.contains(queryLower) || notes.contains(queryLower) || location.contains(queryLower)
        }
        
        if matchingEvents.isEmpty {
            let dateRange = arguments["startDate"] != nil ? "in specified date range" : "in the past and next year"
            return "No events found matching '\(query)' \(dateRange)"
        }
        
        var result = "Found \(matchingEvents.count) event(s) matching '\(query)':\n\n"
        for event in matchingEvents.sorted(by: { $0.startDate < $1.startDate }) {
            result += "• \(event.title ?? "Untitled")\n"
            result += "  ID: \(event.eventIdentifier ?? "unknown")\n"
            result += "  Start: \(formatDate(event.startDate))\n"
            result += "  End: \(formatDate(event.endDate))\n"
            result += "  Calendar: \(event.calendar.title)\n"
            result += occurrenceLine(event)
            
            if let location = event.location, !location.isEmpty {
                result += "  Location: \(location)\n"
            }
            
            // Show snippet of notes if they contain the search term
            if let notes = event.notes, !notes.isEmpty, notes.lowercased().contains(queryLower) {
                let snippet = String(notes.prefix(100))
                result += "  Notes: \(snippet)\(notes.count > 100 ? "..." : "")\n"
            }
            
            result += "\n"
        }
        
        return result
    }
    
    private func requestAccess() async -> Bool {
        if #available(macOS 14.0, *) {
            return (try? await eventStore.requestFullAccessToEvents()) ?? false
        } else {
            return await withCheckedContinuation { continuation in
                eventStore.requestAccess(to: .event) { granted, _ in
                    continuation.resume(returning: granted)
                }
            }
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func sendJSON(_ object: [String: Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject: object) else { return }
        data.append(0x0A) // newline
        FileHandle.standardOutput.write(data)
    }
    
    private func sendError(id: Any?, code: Int, message: String) {
        let response: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id ?? NSNull(),
            "error": ["code": code, "message": message]
        ]
        sendJSON(response)
    }
    
    private func log(_ message: String) {
        fputs("[\(ISO8601DateFormatter().string(from: Date()))] \(message)\n", stderr)
        fflush(stderr)
    }
}

enum RecurrenceSpan: String {
    case this, future, series
    
    /// EventKit has no "whole series" span: that is `.futureEvents` on the first occurrence.
    var eventKitSpan: EKSpan {
        self == .this ? .thisEvent : .futureEvents
    }
}

enum RecurringEvents {
    /// A changed single occurrence has an identifier like "<series>/RID=<number>".
    static func seriesIdentifier(_ eventId: String) -> String {
        eventId.components(separatedBy: "/RID=")[0]
    }
    
    static func parseOccurrenceDate(_ value: String) -> (date: Date, hasTime: Bool)? {
        if let date = formatter("yyyy-MM-dd HH:mm").date(from: value) {
            return (date, true)
        }
        if let date = formatter("yyyy-MM-dd").date(from: value) {
            return (date, false)
        }
        return nil
    }
    
    static func format(_ date: Date) -> String {
        formatter("yyyy-MM-dd HH:mm").string(from: date)
    }
    
    /// Indexes of the start dates that fit the requested day, or the exact minute if a time was given.
    static func matching(_ starts: [Date], wanted: Date, hasTime: Bool, calendar: Calendar = .current) -> [Int] {
        starts.indices.filter {
            calendar.isDate(starts[$0], equalTo: wanted, toGranularity: hasTime ? .minute : .day)
        }
    }
    
    /// Moves `date` by the calendar difference between `old` and `new`, keeping wall-clock time across DST.
    static func shift(_ date: Date, from old: Date, to new: Date, calendar: Calendar = .current) -> Date {
        if date == old { return new }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: old), to: calendar.startOfDay(for: new)).day ?? 0
        let time = calendar.dateComponents([.hour, .minute, .second], from: new)
        guard let day = calendar.date(byAdding: .day, value: days, to: date) else { return date }
        let oldTime = calendar.dateComponents([.hour, .minute, .second], from: old)
        let minutes = ((time.hour ?? 0) - (oldTime.hour ?? 0)) * 60 + (time.minute ?? 0) - (oldTime.minute ?? 0)
        return calendar.date(byAdding: .minute, value: minutes, to: day) ?? day
    }
    
    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
}

struct StdioMessageCodec {
    private var buffer = Data()
    
    mutating func append(_ data: Data) {
        buffer.append(data)
    }
    
    mutating func nextMessage() -> Data? {
        while true {
            trimLeadingLineBreaks()
            
            if let message = nextFramedMessage() {
                return message
            }
            if discardInvalidFramedHeaderIfPresent() {
                continue
            }
            if startsWithContentLengthHeader() {
                return nil
            }
            
            let remainingBytes = buffer.count
            if let message = nextLineMessage() {
                return message
            }
            if buffer.count < remainingBytes {
                continue
            }
            
            return nil
        }
    }
    
    private mutating func nextFramedMessage() -> Data? {
        guard startsWithContentLengthHeader(),
              let headerRange = buffer.range(of: Data("\r\n\r\n".utf8)),
              let headerString = String(data: buffer[..<headerRange.lowerBound], encoding: .utf8),
              let contentLength = parseContentLength(from: headerString) else {
            return nil
        }
        
        let bodyStart = headerRange.upperBound
        guard buffer.count >= bodyStart + contentLength else { return nil }
        
        let message = Data(buffer[bodyStart..<(bodyStart + contentLength)])
        buffer.removeSubrange(0..<(bodyStart + contentLength))
        return message
    }
    
    private mutating func nextLineMessage() -> Data? {
        guard let newlineIndex = buffer.firstIndex(of: 0x0A) else { return nil }
        
        var line = Data(buffer[..<newlineIndex])
        buffer.removeSubrange(0...newlineIndex)
        
        while line.last == 0x0D {
            line.removeLast()
        }
        
        let trimmed = String(data: line, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            return nil
        }
        
        return Data(trimmed.utf8)
    }
    
    private mutating func trimLeadingLineBreaks() {
        while let first = buffer.first, first == 0x0A || first == 0x0D {
            buffer.removeFirst()
        }
    }
    
    private func startsWithContentLengthHeader() -> Bool {
        guard buffer.count >= 15 else { return false }
        let prefix = Data(buffer.prefix(15))
        guard let prefixString = String(data: prefix, encoding: .utf8) else { return false }
        return prefixString.lowercased() == "content-length:"
    }
    
    private func parseContentLength(from header: String) -> Int? {
        for line in header.components(separatedBy: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            
            if parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                guard let value = Int(parts[1].trimmingCharacters(in: .whitespaces)),
                      value >= 0 else {
                    return nil
                }
                return value
            }
        }
        return nil
    }
    
    private mutating func discardInvalidFramedHeaderIfPresent() -> Bool {
        guard startsWithContentLengthHeader(),
              let headerRange = buffer.range(of: Data("\r\n\r\n".utf8)),
              let headerString = String(data: buffer[..<headerRange.lowerBound], encoding: .utf8),
              parseContentLength(from: headerString) == nil else {
            return false
        }
        
        buffer.removeSubrange(0..<headerRange.upperBound)
        return true
    }
}
